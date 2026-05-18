macro package serde_cj.macros

import std.ast.*
import std.collection.*

// @Serde derives `Serializable<T>` (from stdx.serialization.serialization) for a
// struct or class, by reading its var fields in declaration order and emitting:
//
//   public func serialize(): DataModel {
//       return DataModelStruct().add(field<T1>("k1", k1))...
//   }
//   public static func deserialize(dm: DataModel): Self {
//       let dms = match (dm) { case ds: DataModelStruct => ds; case _ => throw ... }
//       return Self(k1: T1.deserialize(dms.get("k1")), k2: ...)
//   }
//
// Requires the annotated type to provide a constructor `init(k1!: T1, k2!: T2, ...)`
// taking the same fields as named args. Field declaration order = wire order.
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

func matchesFieldCtorSignature(params: ArrayList<FuncParam>, fields: ArrayList<FieldInfo>): Bool {
    if (params.size != fields.size) {
        return false
    }
    for (i in 0..fields.size) {
        let param = params[i]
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

func validateConstructor(body: Body, typeRefTokens: Tokens, fields: ArrayList<FieldInfo>): Unit {
    if (fields.isEmpty()) {
        return
    }

    for (decl in body.decls) {
        match (decl) {
            case pc: PrimaryCtorDecl =>
                if (matchesFieldCtorSignature(pc.funcParams, fields)) {
                    return
                }
            case cons: FuncDecl where cons.identifier.value == "init" =>
                if (matchesFieldCtorSignature(cons.funcParams, fields)) {
                    return
                }
            case _ => ()
        }
    }

    var expectedParts = Array<String>(fields.size, repeat: "")
    var idx = 0
    for (field in fields) {
        expectedParts[idx] = "${field.name}!: ${field.typeNode.toTokens()}"
        idx++
    }
    let expected = String.join(expectedParts, delimiter: ", ")
    throw Exception(
        "@Serde requires a constructor matching the serialized fields for `${typeRefTokens}`: init(${expected})"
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
    validateConstructor(body, typeRefTokens, fields)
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
        let argType = constructor.typeArguments[i]
        let key = Token(STRING_LITERAL, "_${i}")
        let varName = Token(IDENTIFIER, "${prefix}${i}")
        chain = quote($chain.add(field<$argType>($key, $varName)))
    }
    return chain
}

func enumDeserializeArgs(constructor: Constructor, payloadVar: Token): Tokens {
    let args = Tokens()
    for (i in 0..constructor.typeArguments.size) {
        let argType = constructor.typeArguments[i]
        let key = Token(STRING_LITERAL, "_${i}")
        if (i > 0) {
            args.append(Token(COMMA, ","))
        }
        args.append(quote(deserializeValue<$argType>($payloadVar, $key)))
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
                    return DataModelStruct().add(field<String>("tag", $tag))
            ))
        } else {
            let pattern = enumPattern(constructor, "v")
            let payload = enumPayloadStructExpr(constructor, "v")
            branches.append(quote(
                case $pattern =>
                    let payload = $payload
                    return DataModelStruct()
                        .add(field<String>("tag", $tag))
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
    let payloadData = Token(IDENTIFIER, "payloadData")
    let payloadContext = Token(STRING_LITERAL, "payload for ${constructorName}")
    let shapeMismatch = Token(STRING_LITERAL, "payload shape mismatch for ${typeRefTokens}.${constructorName}")
    let missingPayload = Token(STRING_LITERAL, "missing payload for ${typeRefTokens}.${constructorName}")
    let ctorId = Token(IDENTIFIER, constructorName)

    if (sameNameConstructors.size == 1 && sameNameConstructors[0].typeArguments.isEmpty()) {
        return quote(
            if (!hasField(dms, "payload")) {
                return $typeRefTokens.$ctorId
            }
            let $payloadData = getRequired(dms, "payload")
            let $payloadVar = expectStruct($payloadData, $payloadContext)
            if ($payloadVar.getFields().isEmpty()) {
                return $typeRefTokens.$ctorId
            }
            throw Exception($shapeMismatch)
        )
    }

    let checks = Tokens()
    if (sameNameConstructors.iterator().any { it => it.typeArguments.isEmpty() }) {
        checks.append(quote(
            if (!hasField(dms, "payload")) {
                return $typeRefTokens.$ctorId
            }
        ))
    } else {
        checks.append(quote(
            if (!hasField(dms, "payload")) {
                throw Exception($missingPayload)
            }
        ))
    }

    checks.append(quote(
        let $payloadData = getRequired(dms, "payload")
        let $payloadVar = expectStruct($payloadData, $payloadContext)
    ))

    for (constructor in sameNameConstructors) {
        let arity = Token(INTEGER_LITERAL, constructor.typeArguments.size.toString())
        let ctorId = constructor.identifier
        if (constructor.typeArguments.isEmpty()) {
            checks.append(quote(
                if ($payloadVar.getFields().size == $arity) {
                    return $typeRefTokens.$ctorId
                }
            ))
        } else {
            let args = enumDeserializeArgs(constructor, payloadVar)
            checks.append(quote(
                if ($payloadVar.getFields().size == $arity) {
                    return $typeRefTokens.$ctorId($args)
                }
            ))
        }
    }

    checks.append(quote(
        throw Exception($shapeMismatch)
    ))
    return checks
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
            let dms = expectStruct(dm, "enum")
            let tag = String.deserialize(getRequired(dms, "tag"))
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
        let ftype = f.typeNode
        let key = Token(STRING_LITERAL, f.name)
        chain = quote($chain.add(field<$ftype>($key, $fname)))
    }
    return quote(
        public func serialize(): DataModel {
            return $chain
        }
    )
}

func generateDeserialize(typeRefTokens: Tokens, fields: ArrayList<FieldInfo>): Tokens {
    let ctorArgs = Tokens()
    for (i in 0..fields.size) {
        let f = fields[i]
        let ftype = f.typeNode
        let key = Token(STRING_LITERAL, f.name)
        if (i > 0) {
            ctorArgs.append(Token(COMMA, ","))
        }
        let namedArg = Token(IDENTIFIER, f.name)
        ctorArgs.append(quote($namedArg: deserializeValue<$ftype>(dms, $key)))
    }
    return quote(
        public static func deserialize(dm: DataModel): $typeRefTokens {
            let dms = match (dm) {
                case ds: DataModelStruct => ds
                case _ => throw Exception("expected DataModelStruct")
            }
            return $typeRefTokens($ctorArgs)
        }
    )
}
