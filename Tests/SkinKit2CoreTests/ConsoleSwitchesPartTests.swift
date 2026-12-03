import Foundation
import Testing
@testable import SkinKit2Core

@Suite("std.consoleSwitches and the console switches fixture")
struct ConsoleSwitchesPartTests {
    static let part = #"{ "use": "std.consoleSwitches", "id": "sw", "layout": { "size": { "width": 380, "height": 64 } } }"#

    static func doc(_ children: String = part) throws -> Skin2Document {
        try Skin2Document.inline(skinJSON(children: children, gameTypes: #"["com.provenance.atari2600"]"#))
    }

    static func resolve(_ doc: Skin2Document, _ inputs: [String], switches: [String: Bool] = [:]) -> Skin2Resolution {
        Skin2Resolver.resolve(doc, in: Skin2Environment(size: Skin2Size(width: 390, height: 844),
                                                        capabilities: Set(inputs.map(Skin2Capabilities.input)),
                                                        switches: switches))
    }

    static let machine2600 = ["console.difficulty.left", "console.difficulty.right", "console.tvType", "console.select", "console.reset"]
    static let machine7800 = ["console.difficulty.left", "console.difficulty.right", "console.pause", "console.select", "console.reset"]
    static let machine5200 = ["console.start", "console.pause", "console.reset"]
    static let positions2600: [String: Bool] = ["console.difficulty.left": false, "console.difficulty.right": true, "console.tvType": true]

    static func ids(_ r: Skin2Resolution) -> [String] { r.controls.compactMap(\.node.id) }

    @Test("Each machine keeps only its own keys and switches, in panel order")
    func eachMachineKeepsItsControls() throws {
        let doc = try Self.doc()
        let r2600 = Self.resolve(doc, Self.machine2600, switches: Self.positions2600)
        #expect(Self.ids(r2600) == ["sw.difficultyLeft", "sw.tvType", "sw.select", "sw.reset", "sw.difficultyRight"])
        #expect(r2600.provided.inputs == Set(Self.machine2600))

        let r7800 = Self.resolve(doc, Self.machine7800, switches: ["console.difficulty.left": true, "console.difficulty.right": false])
        #expect(Self.ids(r7800) == ["sw.difficultyLeft", "sw.pause", "sw.select", "sw.reset", "sw.difficultyRight"])
        #expect(r7800.provided.inputs == Set(Self.machine7800))

        let r5200 = Self.resolve(doc, Self.machine5200)
        #expect(Self.ids(r5200) == ["sw.start", "sw.pause", "sw.reset"])
        #expect(r5200.provided.inputs == Set(Self.machine5200))

        #expect(Self.resolve(doc, []).controls.isEmpty)
    }

    @Test("Present keys pack left to right inside the plate, each at least 44 pt")
    func keysFitThePlate() throws {
        let doc = try Self.doc()
        let r = Self.resolve(doc, Self.machine2600, switches: Self.positions2600)
        let plate = try #require(r.node(id: "sw.plate")?.frame)
        let frames = try Self.ids(r).map { try #require(r.node(id: $0)?.frame) }
        for f in frames {
            #expect(plate.contains(f))
            #expect(f.width >= 44 && f.height >= 44, "\(f)")
        }
        for (a, b) in zip(frames, frames.dropFirst()) { #expect(a.maxX <= b.minX) }
    }

    @Test("A switch the app offers but has not reported is absent")
    func unreportedSwitchIsAbsent() throws {
        let doc = try Self.doc()
        let r = Self.resolve(doc, Self.machine2600, switches: ["console.tvType": false])
        #expect(Self.ids(r) == ["sw.tvType", "sw.select", "sw.reset"])
        #expect(!r.provided.inputs.contains("console.difficulty.left"))
    }

    @Test("Each switch has an on state that moves its lever, and its input is two-position")
    func switchesHaveOnStates() throws {
        let doc = try Self.doc()
        for id in ["sw.difficultyLeft", "sw.tvType", "sw.difficultyRight"] {
            let node = try #require(doc.node(id: id))
            #expect(node.kind == .toggleSwitch)
            #expect(node.inputNames.count == 1)
            #expect(Skin2SemanticInputs.entry(node.inputNames[0])?.kind == .twoPosition)
            let on = try #require(node.states["on"])
            // The `on` position shows the upper lever and hides the lower one (a state patches drawing, not layout).
            #expect(doc.node(id: "\(id)LeverA")?.opacity == 0)
            #expect(on.patch.contains { $0.target == "#\(id)LeverA" && $0.opacity == 1 })
            #expect(on.patch.contains { $0.target == "#\(id)LeverB" && $0.opacity == 0 })
        }
        for id in ["sw.start", "sw.pause", "sw.select", "sw.reset"] {
            #expect(doc.node(id: id)?.kind == .button)
        }
    }

    @Test("Using std.consoleSwitches is parts.std@2.3, controls.switch and both semantic features")
    func usingItNeedsItsFeatures() throws {
        let json = skinJSON(children: Self.part, requires: "[]")
        let source = try Skin2JSON.parse(Data(json.utf8))
        let used = Skin2Features.used(source: source, documents: [try Skin2Document.load(json: source)])
        #expect(used.isSuperset(of: ["parts", "parts.std@2.3", "controls.switch", "inputs.semantic", "inputs.semantic@2.1"]))
        #expect(!used.contains("parts.std@2.2"))
        #expect(Skin2StdParts.featureName23 == "parts.std@2.3" && Skin2StdParts.parts23 == ["std.consoleSwitches"])
    }

    // MARK: The fixture

    static let fixture = "console-switches"

    @Test("The fixture requires parts.std@2.3 and keeps the switches optional")
    func fixtureFeatures() throws {
        let doc = try Skin2Document.fixture(Self.fixture)
        #expect(doc.requires.contains("parts.std@2.3"))
        #expect(Set(doc.optional) == ["inputs.semantic", "inputs.semantic@2.1", "controls.switch"])
        let report = Skin2Validator.validate(data: try Data(contentsOf: Skin2Paths.fixtures.appendingPathComponent("\(Self.fixture)/skin.json")))
        #expect(report.errors.isEmpty, "\(report.errors)")
    }

    @Test("On every trait each machine's controls are provided")
    func fixtureProvidesEachMachine() throws {
        let doc = try Skin2Document.fixture(Self.fixture)
        for trait in Skin2TraitSet.sets(for: doc) {
            for (inputs, switches) in [(Self.machine2600, Self.positions2600),
                                       (Self.machine7800, ["console.difficulty.left": true, "console.difficulty.right": false]),
                                       (Self.machine5200, [:])] {
                var environment = trait.environment
                environment.capabilities = Set(inputs.map(Skin2Capabilities.input))
                environment.switches = switches
                let r = Skin2Resolver.resolve(doc, in: environment)
                #expect(r.provided.inputs.isSuperset(of: inputs), "\(trait.name) \(inputs)")
            }
        }
    }
}
