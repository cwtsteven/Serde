package examples

import std.env.*
import stdx.serialization.serialization.*
import stdx.encoding.json.*

// ----- Envelope helpers -----

func okEnvelope(kind: String, payloadKey: String, payload: JsonValue): String {
    let env = JsonObject()
    env.put("status", JsonString("ok"))
    env.put("kind", JsonString(kind))
    env.put(payloadKey, payload)
    return env.toString()
}

func errEnvelope(kind: String, errorKind: String, msg: String): String {
    let env = JsonObject()
    env.put("status", JsonString("error"))
    env.put("kind", JsonString(kind))
    env.put("error", JsonString(errorKind))
    env.put("msg", JsonString(msg))
    return env.toString()
}

func classifyError(msg: String): String {
    if (msg.contains("JsonException")) {
        return "json_parse_error"
    }
    if (msg.contains("DataModelException")) {
        return "decode_error"
    }
    if (msg.contains("missing required field")) {
        return "decode_error"
    }
    return "runtime_error"
}

// ----- Per-kind dispatchers -----
// Each returns a JsonValue payload to embed in the envelope.

func runType(typeName: String, jsonIn: String): JsonValue {
    match (typeName) {
        case "UserProfile" =>
            let profile = UserProfile.deserialize(DataModel.fromJson(JsonValue.fromStr(jsonIn)))
            return profile.serialize().toJson()
        case _ => throw Exception("unknown type: ${typeName}")
    }
}

func runGlobal(name: String): JsonValue {
    match (name) {
        case "defaultProfile" => return defaultProfile.serialize().toJson()
        case _ => throw Exception("unknown global: ${name}")
    }
}

func runFn(name: String, jsonIn: String): JsonValue {
    match (name) {
        case "displayName" =>
            let profile = UserProfile.deserialize(DataModel.fromJson(JsonValue.fromStr(jsonIn)))
            return JsonString(displayName(p: profile))
        case _ => throw Exception("unknown fn: ${name}")
    }
}

// ----- Entry -----

main(): Int64 {
    let argv = getCommandLine()
    if (argv.size < 2) {
        eprintln("Usage:")
        eprintln("  examples type   <typeName>   <jsonInput>")
        eprintln("  examples global <globalName>")
        eprintln("  examples fn     <fnName>     <jsonInput>")
        return 2
    }
    let kind = argv[1]

    try {
        match (kind) {
            case "type" =>
                if (argv.size < 4) { throw Exception("type requires <typeName> <jsonInput>") }
                println(okEnvelope("type", "out", runType(argv[2], argv[3])))
            case "global" =>
                if (argv.size < 3) { throw Exception("global requires <globalName>") }
                println(okEnvelope("global", "out", runGlobal(argv[2])))
            case "fn" =>
                if (argv.size < 4) { throw Exception("fn requires <fnName> <jsonInput>") }
                println(okEnvelope("fn", "return", runFn(argv[2], argv[3])))
            case _ =>
                println(errEnvelope(kind, "usage", "unknown subcommand: ${kind}"))
                return 2
        }
    } catch (e: Exception) {
        let m = "${e}"
        println(errEnvelope(kind, classifyError(m), m))
        return 1
    }
    return 0
}
