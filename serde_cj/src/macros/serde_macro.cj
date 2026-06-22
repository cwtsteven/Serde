macro package serde_cj.macros

import std.ast.*
import std.collection.*

// @Serde derives `Serializable<T>` (from stdx.serialization.serialization) for a
// struct or class, by reading its var fields in declaration order and emitting:
//
//   public init(_serde!: SerdeTemp, k1!: T1, k2!: T2, ...) { ... }
//   public func serialize(): DataModel { ... }
//   public static func deserialize(dm: DataModel): Self { ... }
//
// When no matching serde constructor is already present, the macro injects the
// `init(_serde!: SerdeTemp, ...)` taking stored fields as named args in
// declaration order. `deserialize` passes `SerdeTemp()` first.
public macro Serde(input: Tokens): Tokens {
    let decl = parseDecl(input)

    match (decl) {
        case sd: StructDecl =>
            let fields = extractFields(sd.body)
            let genericParams = extractGenericParams(sd)
            attachSerializable(sd.identifier, genericParams, fields, sd.superTypes, sd.genericConstraint, sd.body)
            sd.superTypeBitAnds = rebuildBitAnds(sd.superTypes.size)
            return sd.toTokens()
        case cd: ClassDecl =>
            let fields = extractFields(cd.body)
            let genericParams = extractGenericParams(cd)
            attachSerializable(cd.identifier, genericParams, fields, cd.superTypes, cd.genericConstraint, cd.body)
            cd.superTypeBitAnds = rebuildBitAnds(cd.superTypes.size)
            return cd.toTokens()
        case ed: EnumDecl =>
            let genericParams = extractGenericParams(ed)
            attachEnumSerializable(ed.identifier, genericParams, ed.constructors, ed.superTypes, ed.genericConstraint, ed.decls, ed.ellipsis)
            ed.superTypeBitAnds = rebuildBitAnds(ed.superTypes.size)
            return ed.toTokens()
        case _ =>
            throw Exception("@Serde can only be applied to struct, class, or enum declarations")
    }
}

class FieldInfo {
    FieldInfo(
        public let name: String,
        public let nameToken: Token,
        public let typeNode: TypeNode
    ) {}
}

extend FuncParam {
    prop isNamed: Bool {
        get() {
            not.kind != ILLEGAL
        }
    }
}

func extractFields(body: Body): ArrayList<FieldInfo> {
    let fields = ArrayList<FieldInfo>()
    for (decl in body.decls) {
        match (decl) {
            case v: VarDecl =>
                let hasStatic = v.modifiers.iterator().any { mod =>
                    mod.keyword.kind == STATIC
                }
                if (!hasStatic) {
                    try {
                        let fieldType = v.declType
                        fields.add(FieldInfo(v.identifier.value, v.identifier, fieldType))
                    } catch (_: Exception) {
                        throw Exception(
                            "@Serde requires explicit field types; field `${v.identifier.value}` is missing a declared type"
                        )
                    }
                }
            case _ => ()
        }
    }
    return fields
}

func extractGenericParams(decl: Decl): Tokens {
    return try {
        decl.genericParam.parameters
    } catch (_: Exception) {
        Tokens()
    }
}

func buildTypeRefTokens(typeName: Token, genericParams: Tokens): Tokens {
    if (genericParams.size == 0) {
        return typeName.toTokens()
    }
    return typeName.toTokens() + GenericParam(genericParams).toTokens()
}

func buildSerializableSuperType(typeName: Token, genericParams: Tokens): RefType {
    let tokens = Tokens()
    tokens.append(Token(IDENTIFIER, "Serializable"))
    tokens.append(Token(TokenKind.LT, "<"))
    tokens.append(typeName)
    if (genericParams.size != 0) {
        tokens.append(GenericParam(genericParams).toTokens())
    }
    tokens.append(Token(TokenKind.GT, ">"))
    return RefType(tokens)
}

func buildSerializableConstraint(paramName: String, includeWhere: Bool): GenericConstraint {
    let typeArg = Token(IDENTIFIER, paramName)
    let upperBounds = ArrayList<TypeNode>()
    upperBounds.add(RefType(quote(Serializable<$typeArg>)))
    let constraint = GenericConstraint()
    if (includeWhere) {
        constraint.keyword = Token(WHERE, "where")
    }
    constraint.typeArgument = RefType(typeArg.toTokens())
    constraint.upperBound = Token(UPPERBOUND, "<:")
    constraint.upperBounds = upperBounds
    return constraint
}

func addSerializableConstraintsIfNeeded(genericConstraints: ArrayList<GenericConstraint>, genericParams: Tokens): Unit {
    for (tok in genericParams) {
        if (tok.kind != IDENTIFIER) {
            continue
        }
        let alreadyConstrained = genericConstraints.iterator().any { constraint =>
            "${constraint.typeArgument.toTokens()}" == tok.value
        }
        if (!alreadyConstrained) {
            genericConstraints.add(buildSerializableConstraint(tok.value, genericConstraints.isEmpty()))
        }
    }
}

func sameType(lhs: TypeNode, rhs: TypeNode): Bool {
    return "${lhs.toTokens()}" == "${rhs.toTokens()}"
}

// Returns a token form of `typeNode` suitable for a `Type.deserialize(...)`
// static call. A leading `?` (optional sugar) does not parse as
// `?T.deserialize`, so rewrite each leading `?` into an `Option<...>` wrapper
// (e.g. `?String` -> `Option<String>`, `??T` -> `Option<Option<T>>`). Inner
// `?` (e.g. `Array<?String>`) is left untouched and parses fine.
func staticDispatchType(typeNode: TypeNode): Tokens {
    let toks = typeNode.toTokens()
    var quests = 0
    let rest = Tokens()
    var started = false
    for (t in toks) {
        if (!started && t.kind == QUEST) {
            quests++
        } else {
            started = true
            rest.append(t)
        }
    }
    if (quests == 0) {
        return toks
    }
    var result = rest
    for (_ in 0..quests) {
        result = quote(Option<$result>)
    }
    return result
}

func isSerdeTempType(typeNode: TypeNode): Bool {
    return "${typeNode.toTokens()}" == "SerdeTemp"
}

func matchesSerdeTempCtorSignature(params: ArrayList<FuncParam>, fields: ArrayList<FieldInfo>): Bool {
    if (params.size != fields.size + 1) {
        return false
    }
    if (!params[0].isNamed || params[0].identifier.value != "_serde" || !isSerdeTempType(params[0].paramType)) {
        return false
    }
    for (i in 0..fields.size) {
        let param = params[i + 1]
        let field = fields[i]
        if (!param.isNamed) {
            return false
        }
        if (param.identifier.value != field.name) {
            return false
        }
        if (!sameType(param.paramType, field.typeNode)) {
            return false
        }
    }
    return true
}

func hasSerdeConstructor(body: Body, fields: ArrayList<FieldInfo>): Bool {
    for (decl in body.decls) {
        match (decl) {
            case pc: PrimaryCtorDecl =>
                if (matchesSerdeTempCtorSignature(pc.funcParams, fields)) {
                    return true
                }
            case cons: FuncDecl where cons.identifier.value == "init" =>
                if (matchesSerdeTempCtorSignature(cons.funcParams, fields)) {
                    return true
                }
            case _ => ()
        }
    }
    return false
}

func ensureSerdeConstructor(body: Body, fields: ArrayList<FieldInfo>): Unit {
    if (hasSerdeConstructor(body, fields)) {
        return
    }
    body.decls.add(FuncDecl(generateSerdeConstructor(fields)))
}

func generateSerdeConstructor(fields: ArrayList<FieldInfo>): Tokens {
    let params = quote(_serde!: SerdeTemp)
    let assignments = Tokens()
    for (f in fields) {
        let paramName = f.nameToken
        params.append(Token(COMMA, ","))
        params.append(quote($(paramName)!: $(f.typeNode)))
        assignments.append(quote(
            this.$(paramName) = $(paramName)
        ))
    }
    return quote(
        public init($params) {
            $assignments
        }
    )
}

func attachSerializable(
    typeName: Token,
    genericParams: Tokens,
    fields: ArrayList<FieldInfo>,
    superTypes: ArrayList<TypeNode>,
    genericConstraints: ArrayList<GenericConstraint>,
    body: Body
): Unit {
    let typeRefTokens = buildTypeRefTokens(typeName, genericParams)
    ensureSerdeConstructor(body, fields)
    addSerializableConstraintsIfNeeded(genericConstraints, genericParams)
    superTypes.add(buildSerializableSuperType(typeName, genericParams))
    body.decls.add(FuncDecl(generateSerialize(fields)))
    body.decls.add(FuncDecl(generateDeserialize(typeRefTokens, fields)))
}

func enumPattern(constructor: Constructor, prefix: String): Tokens {
    if (constructor.typeArguments.isEmpty()) {
        return constructor.identifier.toTokens()
    }

    let vars = Tokens()
    for (i in 0..constructor.typeArguments.size) {
        if (i > 0) {
            vars.append(Token(COMMA, ","))
        }
        vars.append(Token(IDENTIFIER, "${prefix}${i}"))
    }
    return quote($(constructor.identifier)($vars))
}

func enumPayloadStructExpr(constructor: Constructor, prefix: String): Tokens {
    var chain = quote(DataModelStruct())
    for (i in 0..constructor.typeArguments.size) {
        let key = Token(STRING_LITERAL, "_${i}")
        let varName = Token(IDENTIFIER, "${prefix}${i}")
        chain = quote($chain.add(Field($key, $varName.serialize())))
    }
    return chain
}

func enumDeserializeArgs(constructor: Constructor, payloadVar: Token): Tokens {
    let args = Tokens()
    for (i in 0..constructor.typeArguments.size) {
        let staticType = staticDispatchType(constructor.typeArguments[i])
        let key = Token(STRING_LITERAL, "_${i}")
        if (i > 0) {
            args.append(Token(COMMA, ","))
        }
        args.append(quote($staticType.deserialize($payloadVar.get($key))))
    }
    return args
}

func generateEnumSerialize(constructors: ArrayList<Constructor>): Tokens {
    let branches = Tokens()
    for (constructor in constructors) {
        let tag = Token(STRING_LITERAL, constructor.identifier.value)
        if (constructor.typeArguments.isEmpty()) {
            branches.append(quote(
                case $(constructor.identifier) =>
                    return DataModelStruct().add(Field("tag", $tag.serialize()))
            ))
        } else {
            let pattern = enumPattern(constructor, "v")
            let payload = enumPayloadStructExpr(constructor, "v")
            branches.append(quote(
                case $pattern =>
                    let payload = $payload
                    return DataModelStruct()
                        .add(Field("tag", $tag.serialize()))
                        .add(Field("payload", payload))
            ))
        }
    }

    return quote(
        public func serialize(): DataModel {
            match (this) {
                $branches
            }
        }
    )
}

func generateEnumTagCheck(
    typeRefTokens: Tokens,
    constructorName: String,
    sameNameConstructors: ArrayList<Constructor>
): Tokens {
    let payloadVar = Token(IDENTIFIER, "payload")
    let payloadContext = Token(STRING_LITERAL, "expected DataModelStruct payload for ${constructorName}")
    let shapeMismatch = Token(STRING_LITERAL, "payload shape mismatch for ${typeRefTokens}.${constructorName}")
    let missingPayload = Token(STRING_LITERAL, "missing payload for ${typeRefTokens}.${constructorName}")
    let ctorId = Token(IDENTIFIER, constructorName)

    // A missing/absent "payload" key reads back as DataModelNull (stdx
    // DataModelStruct.get), so the absent/struct/other cases collapse into a
    // single inline match -- no runtime helpers required.
    if (sameNameConstructors.size == 1 && sameNameConstructors[0].typeArguments.isEmpty()) {
        return quote(
            match (dms.get("payload")) {
                case _: DataModelNull => return $typeRefTokens.$ctorId
                case $payloadVar: DataModelStruct =>
                    if ($payloadVar.getFields().isEmpty()) {
                        return $typeRefTokens.$ctorId
                    }
                    throw Exception($shapeMismatch)
                case _ => throw DataModelException($payloadContext)
            }
        )
    }

    var missingBranch = quote(throw Exception($missingPayload))
    if (sameNameConstructors.iterator().any { it => it.typeArguments.isEmpty() }) {
        missingBranch = quote(return $typeRefTokens.$ctorId)
    }

    let arityChecks = Tokens()
    for (constructor in sameNameConstructors) {
        let arity = Token(INTEGER_LITERAL, constructor.typeArguments.size.toString())
        let cid = constructor.identifier
        if (constructor.typeArguments.isEmpty()) {
            arityChecks.append(quote(
                if ($payloadVar.getFields().size == $arity) {
                    return $typeRefTokens.$cid
                }
            ))
        } else {
            let args = enumDeserializeArgs(constructor, payloadVar)
            arityChecks.append(quote(
                if ($payloadVar.getFields().size == $arity) {
                    return $typeRefTokens.$cid($args)
                }
            ))
        }
    }

    return quote(
        match (dms.get("payload")) {
            case _: DataModelNull => $missingBranch
            case $payloadVar: DataModelStruct =>
                $arityChecks
                throw Exception($shapeMismatch)
            case _ => throw DataModelException($payloadContext)
        }
    )
}

func generateEnumDeserialize(typeRefTokens: Tokens, constructors: ArrayList<Constructor>): Tokens {
    let seen = HashSet<String>()
    let checks = Tokens()
    let unknownTag = Token(STRING_LITERAL, "unknown enum tag for ${typeRefTokens}: ")

    for (constructor in constructors) {
        let ctorName = constructor.identifier.value
        if (seen.contains(ctorName)) {
            continue
        }
        seen.add(ctorName)

        let sameNameConstructors = ArrayList<Constructor>()
        for (candidate in constructors) {
            if (candidate.identifier.value == ctorName) {
                sameNameConstructors.add(candidate)
            }
        }

        let tag = Token(STRING_LITERAL, ctorName)
        let branch = generateEnumTagCheck(typeRefTokens, ctorName, sameNameConstructors)
        checks.append(quote(
            if (tag == $tag) {
                $branch
            }
        ))
    }

    return quote(
        public static func deserialize(dm: DataModel): $typeRefTokens {
            let dms = match (dm) {
                case ds: DataModelStruct => ds
                case _ => throw DataModelException("expected DataModelStruct for enum")
            }
            let tag = String.deserialize(dms.get("tag"))
            $checks
            throw Exception($unknownTag + tag)
        }
    )
}

func attachEnumSerializable(
    typeName: Token,
    genericParams: Tokens,
    constructors: ArrayList<Constructor>,
    superTypes: ArrayList<TypeNode>,
    genericConstraints: ArrayList<GenericConstraint>,
    decls: ArrayList<Decl>,
    ellipsis: Token
): Unit {
    if (ellipsis.kind == ELLIPSIS) {
        throw Exception("@Serde does not support non-exhaustive enum (`...`) yet")
    }

    addSerializableConstraintsIfNeeded(genericConstraints, genericParams)
    superTypes.add(buildSerializableSuperType(typeName, genericParams))

    let typeRefTokens = buildTypeRefTokens(typeName, genericParams)
    decls.add(FuncDecl(generateEnumSerialize(constructors)))
    decls.add(FuncDecl(generateEnumDeserialize(typeRefTokens, constructors)))
}

func rebuildBitAnds(superTypeCount: Int64): Tokens {
    let bitAnds = Tokens()
    if (superTypeCount > 1) {
        for (_ in 0..(superTypeCount - 1)) {
            bitAnds.append(Token(BITAND, "&"))
        }
    }
    return bitAnds
}

func generateSerialize(fields: ArrayList<FieldInfo>): Tokens {
    var chain = quote(DataModelStruct())
    for (f in fields) {
        let fname = f.nameToken
        let key = Token(STRING_LITERAL, f.name)
        // Direct `value.serialize()` instead of the generic `field<T>(...)`:
        // routing a generic-container value through `field<T>` triggers a
        // runtime witness-table lookup (`Serializable<Array<...>>`) that aborts
        // (`funcTable is nullptr`) when stdx is dynamically linked. A concrete
        // method call is resolved statically and avoids the dispatch.
        chain = quote($chain.add(Field($key, $fname.serialize())))
    }
    return quote(
        public func serialize(): DataModel {
            return $chain
        }
    )
}

func generateDeserialize(typeRefTokens: Tokens, fields: ArrayList<FieldInfo>): Tokens {
    let ctorArgs = quote(_serde: SerdeTemp())
    for (i in 0..fields.size) {
        let f = fields[i]
        let staticType = staticDispatchType(f.typeNode)
        let key = Token(STRING_LITERAL, f.name)
        ctorArgs.append(Token(COMMA, ","))
        let namedArg = Token(IDENTIFIER, f.name)
        // Read the field via stdx `DataModelStruct.get` and decode it with a
        // concrete `Type.deserialize(...)` (resolved statically, so it avoids the
        // generic-witness dispatch that aborts on dynamically-linked containers).
        // A missing required field reads back as DataModelNull and the concrete
        // deserialize rejects it; a missing optional field decodes to None.
        ctorArgs.append(quote($namedArg: $staticType.deserialize(dms.get($key))))
    }
    return quote(
        public static func deserialize(dm: DataModel): $typeRefTokens {
            let dms = match (dm) {
                case ds: DataModelStruct => ds
                case _ => throw DataModelException("expected DataModelStruct")
            }
            return $typeRefTokens($ctorArgs)
        }
    )
}
