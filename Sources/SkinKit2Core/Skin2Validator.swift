import Foundation

@frozen public enum Skin2Severity: String, Codable, Sendable { case error, warning }

/// One validation finding. `pointer` is a JSON Pointer into `skin.json` (for nodes inside parts or variants, into
/// the expanded document, which mirrors the source except that `use` is replaced by the part's node).
public struct Skin2Issue: Equatable, Hashable, Sendable, CustomStringConvertible {
    public var severity: Skin2Severity
    public var pointer: String
    public var message: String

    public init(_ severity: Skin2Severity, _ pointer: String, _ message: String) {
        self.severity = severity; self.pointer = pointer; self.message = message
    }

    public var description: String { "\(severity.rawValue) \(pointer.isEmpty ? "/" : pointer): \(message)" }
}

public struct Skin2ValidationReport: Sendable {
    public var issues: [Skin2Issue]
    /// The base document, when it loaded.
    public var document: Skin2Document?

    public var errors: [Skin2Issue] { issues.filter { $0.severity == .error } }
    public var warnings: [Skin2Issue] { issues.filter { $0.severity == .warning } }
    public var isValid: Bool { errors.isEmpty }
}

/// Validates a `skin.json` (sections 1, 3, 6, 8.1, 11): it loads (schema shape, tokens, parts, every theme and
/// variant), `requires` matches the content, the limits hold, ids and references are sound, inputs fit the
/// control kinds and game types, and on every trait set the skin bakes to, no two hit frames overlap.
@frozen public enum Skin2Validator {
    /// The size controls should reach on their short side at unit 1 (a warning).
    public static let minimumControlSide = 44.0

    /// Reads an image the skin names, by its `src` as written (a path under `assets/`), or nil when the bundle
    /// doesn't have it.
    public typealias AssetReader = (String) -> Data?

    /// Longest side of a raster image, in pixels: the classic skin renderer's cap (section 11).
    public static let maxImageSide = 4096
    /// Decoded size of all the skin's raster images together, at 4 bytes per pixel (section 11).
    public static let maxImageBytes = 64 * 1024 * 1024

    /// A reader for the `assets/` folder of an unpacked bundle. Paths that leave the folder read as missing.
    public static func assetReader(directory: URL) -> AssetReader {
        let root = directory.standardizedFileURL
        return { src in
            let url = root.appendingPathComponent(src).standardizedFileURL
            guard url.path.hasPrefix(root.path + "/") else { return nil }
            return try? Data(contentsOf: url)
        }
    }

    /// Built-in overlays may retain overlapping hit regions when their host owns touch routing.
    @frozen public enum HitOverlapPolicy: Sendable {
        case reject
        case warn
    }

    /// `assets`: pass a reader to check the image limits (section 11); without one the images aren't opened.
    public static func validate(data: Data, library: [String: Skin2JSON] = [:],
                                hitOverlapPolicy: HitOverlapPolicy = .reject, assets: AssetReader? = nil) -> Skin2ValidationReport {
        guard data.count <= Skin2Document.maxFileBytes else {
            return Skin2ValidationReport(issues: [Skin2Issue(.error, "", "skin.json is \(data.count) bytes; the limit is \(Skin2Document.maxFileBytes)")])
        }
        let json: Skin2JSON
        do { json = try Skin2JSON.parse(data) } catch {
            return Skin2ValidationReport(issues: [Skin2Issue(.error, "", "not valid JSON: \(error.localizedDescription)")])
        }
        return validate(json: json, library: library, hitOverlapPolicy: hitOverlapPolicy, assets: assets)
    }

    public static func validate(json: Skin2JSON, library: [String: Skin2JSON] = [:],
                                hitOverlapPolicy: HitOverlapPolicy = .reject, assets: AssetReader? = nil) -> Skin2ValidationReport {
        var v = Run()
        let base: Skin2Document
        do { base = try Skin2Document.load(json: json, library: library) } catch let e as Skin2Error {
            return Skin2ValidationReport(issues: [Skin2Issue(.error, e.pointer, e.message)])
        } catch {
            return Skin2ValidationReport(issues: [Skin2Issue(.error, "", "\(error)")])
        }

        var docs: [(label: String, doc: Skin2Document)] = [("", base)]
        for theme in base.themeNames {
            do { docs.append(("theme \(theme)", try Skin2Document.load(json: json, theme: theme, library: library))) } catch let e as Skin2Error {
                v.error(e.pointer, "theme \(theme): \(e.message)")
            } catch {}
        }
        for variant in base.variants.keys.sorted() {
            do { docs.append(("variant \(variant)", try Skin2Document.load(json: json, variant: variant, library: library))) } catch let e as Skin2Error {
                v.error(e.pointer, "variant \(variant): \(e.message)")
            } catch {}
        }

        v.checkDocumentKeys(base, json: json, documents: docs.map(\.doc))
        // Every tree: a theme's string tokens can reach ids, inputs and asset paths, a variant's patches anything.
        // A themed or variant tree reports only what the base tree doesn't already.
        v.checkTree(base, label: "")
        let reported = Set(v.issues.map { [$0.pointer, $0.message] })
        for (label, doc) in docs where !label.isEmpty {
            var t = Run()
            t.checkTree(doc, label: label)
            let suffix = " (\(label))"
            for issue in t.issues {
                let plain = issue.message.hasSuffix(suffix) ? String(issue.message.dropLast(suffix.count)) : issue.message
                if !reported.contains([issue.pointer, plain]) { v.add(issue) }
            }
            // A theme's string tokens and a variant's patches can name other images.
            v.sources.append(contentsOf: t.sources)
        }
        for (label, doc) in docs {
            v.checkLayout(doc, label: label, hitOverlapPolicy: hitOverlapPolicy)
        }
        if let assets { v.checkImages(assets) }
        return Skin2ValidationReport(issues: v.issues, document: base)
    }

    struct Run {
        var issues: [Skin2Issue] = []
        /// Every image `src` the tree names (valid paths only) and where, for the image limits.
        var sources: [(src: String, pointer: String)] = []

        mutating func add(_ i: Skin2Issue) { if !issues.contains(i) { issues.append(i) } }
        mutating func error(_ p: String, _ m: String) { add(Skin2Issue(.error, p, m)) }
        mutating func warn(_ p: String, _ m: String) { add(Skin2Issue(.warning, p, m)) }

        // MARK: Document level

        mutating func checkDocumentKeys(_ doc: Skin2Document, json: Skin2JSON, documents: [Skin2Document]) {
            let used = Skin2Features.used(source: json, documents: documents)
            let listed = Set(doc.requires).union(doc.optional)
            for (i, name) in doc.requires.enumerated() where !Skin2Features.all.contains(name) {
                warn("/requires/\(i)", "\"\(name)\" is not a 2.0 feature name; readers that don't know it fall back to the classic skin")
            }
            for name in used.subtracting(listed).sorted() {
                error("/requires", "the skin uses \(name) but does not list it in requires or optional")
            }
            for (i, name) in doc.optional.enumerated() {
                if !Skin2Features.all.contains(name) {
                    error("/optional/\(i)", "\"\(name)\" is not a 2.0 feature name")
                } else if doc.requires.contains(name) {
                    error("/optional/\(i)", "\(name) is in both requires and optional; list it once")
                } else if !used.contains(name) {
                    warn("/optional/\(i)", "optional lists \(name), which the skin does not use")
                }
            }
            for (i, name) in doc.requires.enumerated() where Skin2Features.all.contains(name) && !used.contains(name) {
                warn("/requires/\(i)", "requires lists \(name), which the skin does not use")
            }
            if doc.display != nil, doc.bake != nil {
                error("/bake", "a display skin is never baked as a controller")
            } else if let traits = doc.bake?.traits {
                for family in Skin2TraitSet.requiredFamilies where !traits.contains(family) {
                    error("/bake/traits", "bake.traits must include \(family): the base representations must be a complete classic skin")
                }
            }
            for (i, gt) in doc.gameTypes.enumerated() where doc.display == nil && Skin2Inputs.inputs(forGameType: gt) == nil {
                warn("/gameTypes/\(i)", "no input table for game type \"\(gt)\"; its inputs are not checked")
            }
            if let screens = doc.screens {
                for (i, id) in screens.enumerated() {
                    let node = doc.node(id: id)
                    if node?.type != .screen {
                        error("/screens/\(i)", "\"\(id)\" is not the id of a screen node")
                    } else if node?.isAccessoryScreen == true {
                        error("/screens/\(i)", "\"\(id)\" is an accessory screen; screens lists game screens")
                    }
                }
            }
        }

        // MARK: Tree

        struct Context {
            var control: Skin2Node?
            var controlPointer: String?
            var hasRepeatingAncestor = false
            /// The enclosing panel, and the id of the control that is its handle.
            var panel: Skin2Panel?
        }

        /// Panel names seen so far in the tree being checked, with where.
        var panelSeen: [String: String] = [:]
        /// The open flags of the tree's panels: the only `panel.*` flags a condition may read.
        var panelFlags: Set<String> = []

        mutating func checkTree(_ doc: Skin2Document, label: String) {
            let suffix = label.isEmpty ? "" : " (\(label))"
            let count = doc.root.nodeCount
            var accessory = 0
            doc.root.preorder { if $0.isAccessoryScreen { accessory += 1 } }
            if accessory > Skin2Capabilities.maxAccessoryScreens {
                error("/root", "the skin has \(accessory) accessory screens; the limit is \(Skin2Capabilities.maxAccessoryScreens) accessory screens\(suffix)")
            }
            if count > Skin2Document.maxNodes {
                error("/root", "the skin has \(count) nodes after expanding parts; the limit is \(Skin2Document.maxNodes)\(suffix)")
            }
            let panels = doc.panels
            if panels.count > Skin2Panel.maxPanels {
                error("/root", "the skin has \(panels.count) panels; the limit is \(Skin2Panel.maxPanels) panels\(suffix)")
            }
            panelSeen = [:]
            panelFlags = Set(panels.map(\.openFlag))
            var ids: [String: String] = [:]
            var seenScreen = false
            visit(doc.root, pointer: "/root", context: Context(), doc: doc, ids: &ids, seenScreen: &seenScreen, suffix: suffix)
            if doc.display != nil, !seenScreen { error("/root", "a display skin needs a game screen") }
        }

        mutating func visit(_ n: Skin2Node, pointer p: String, context: Context, doc: Skin2Document,
                            ids: inout [String: String], seenScreen: inout Bool, suffix: String) {
            // Anchors are checked before this node's id is recorded: a node can't anchor to itself.
            var layouts: [(Skin2Layout, String)] = n.layout.map { [($0, p + "/layout")] } ?? []
            for (i, w) in n.when.enumerated() { if let l = w.patch.layout { layouts.append((l, "\(p)/when/\(i)/layout")) } }
            for (l, lp) in layouts {
                checkLengths(l, at: lp, suffix: suffix)
                switch l.anchor?.to {
                case .node(let id)?:
                    if ids[id] == nil {
                        error(lp + "/anchor/to", "anchors to #\(id), which is not a node earlier in document order\(suffix)")
                    }
                case .screen?:
                    if !seenScreen { error(lp + "/anchor/to", "anchors to screen, but no screen node comes earlier\(suffix)") }
                default: break
                }
            }

            var conditions: [(Skin2Condition, String)] = []
            if case .when(let c)? = n.visible { conditions.append((c, p + "/visible")) }
            for (i, w) in n.when.enumerated() {
                conditions.append((w.condition, "\(p)/when/\(i)"))
                if case .when(let c)? = w.patch.visible { conditions.append((c, "\(p)/when/\(i)/visible")) }
            }
            for (c, cp) in conditions {
                if let flag = c.flag, flag.hasPrefix(Skin2Panel.flagPrefix), !panelFlags.contains(flag) {
                    error(cp + "/flag", "\"\(flag)\" is not the open flag of a panel in this skin; flags starting with \(Skin2Panel.flagPrefix) are reserved\(suffix)")
                }
                for name in c.has ?? [] where !Skin2Capabilities.isKnown(name) {
                    error(cp + "/has", "\"\(name)\" is not a capability (\(Skin2Capabilities.pictureSources.map(Skin2Capabilities.picture).joined(separator: ", ")), input.<name>)\(suffix)")
                }
            }

            if let id = n.id {
                if let first = ids[id] {
                    error(p + "/id", "id \"\(id)\" is already used at \(first)\(suffix)")
                } else {
                    ids[id] = p
                }
            }
            if n.type == .screen, !n.isAccessoryScreen {
                if doc.display != nil, context.panel != nil {
                    error(p, "a TV game screen belongs outside accessory panels" + suffix)
                }
                seenScreen = true
            }

            switch n.type {
            case .control:
                if doc.display != nil {
                    if context.panel == nil {
                        error(p, "controls cannot appear in ordinary TV artwork" + suffix)
                    } else if let kind = n.kind, !kind.supportsDisplayPanelFocus {
                        error(p + "/kind", "display panel controls must be buttons, triggers or actions" + suffix)
                    }
                }
                checkControl(n, at: p, doc: doc, suffix: suffix)
            case .screen:
                if n.id == nil { error(p, "a screen needs an id\(suffix)") }
                if n.isAccessoryScreen, let source = n.source {
                    if !Skin2Capabilities.pictureSources.contains(source) {
                        error(p + "/source", "\"\(source)\" is not a picture source: use game or \(Skin2Capabilities.pictureSources.joined(separator: ", "))\(suffix)")
                    }
                    if n.screenRole != nil { error(p + "/role", "an accessory screen takes no role: it is never the game picture\(suffix)") }
                    if n.placement != nil { error(p + "/placement", "an accessory screen takes no placement\(suffix)") }
                    if (n.repeat?.count ?? 1) > 1 {
                        error(p + "/repeat", "an accessory screen cannot repeat\(suffix)")
                    } else if context.hasRepeatingAncestor {
                        error(p, "an accessory screen cannot have a repeating ancestor\(suffix)")
                    }
                }
            case .group:
                if let panel = n.panel { checkPanel(panel, node: n, at: p, context: context, suffix: suffix) }
                if (n.stack != nil || n.grid != nil), n.layout?.size != nil, n.layout?.frame == nil, n.layout?.inset == nil {
                    warn(p + "/layout/size", "a stack or grid group takes its size from its children; size is ignored (use frame or inset for a fixed size)\(suffix)")
                }
                if n.stack?.distribute == .spaceBetween, n.layout?.frame == nil, n.layout?.inset == nil {
                    warn(p + "/stack/distribute", "spaceBetween has no room to spread into unless the group has a frame or an inset\(suffix)")
                }
            case .image:
                if let src = n.src {
                    if let problem = Self.assetPathProblem(src) { error(p + "/src", problem + suffix) } else { sources.append((src, p + "/src")) }
                }
            case .text:
                if let family = n.font?.family, family.contains("/") || family.contains("..") || family.contains(":") {
                    error(p + "/font/family", "a font family names a file in assets/fonts/, not a path or URL\(suffix)")
                }
                if let size = n.font?.size, size.usesSafeArea { error(p + "/font/size", "safe is only allowed in offset and inset\(suffix)") }
            case .shape:
                break
            }
            // Every paint the node can show: its own fills and those its `when` and state patches set.
            var paints: [(String, [Skin2Paint])] = [(p, n.fills)]
            for (i, w) in n.when.enumerated() { paints.append(("\(p)/when/\(i)", w.patch.fills ?? [])) }
            for name in n.states.keys.sorted() {
                for (j, patch) in (n.states[name]?.patch ?? []).enumerated() {
                    paints.append((Skin2Pointer.appending(p + "/states", name) + "/patch/\(j)", patch.fills ?? []))
                }
            }
            for (base, fills) in paints {
                for (i, paint) in fills.enumerated() {
                    if let src = paint.src {
                        if let problem = Self.assetPathProblem(src) {
                            error("\(base)/fills/\(i)/src", problem + suffix)
                        } else {
                            sources.append((src, "\(base)/fills/\(i)/src"))
                        }
                    }
                }
            }
            checkPaintLengths(n, at: p, suffix: suffix)

            if n.duplicate, n.type != .screen, n.type != .control {
                error(p + "/duplicate", "duplicate belongs on a screen or a control: it says the node does not claim its picture or input\(suffix)")
            }
            if n.role == .knob, context.control?.kind != .thumbstick {
                error(p + "/role", "role knob belongs inside a thumbstick control\(suffix)")
            }
            if n.repeat != nil, n.type == .control {
                error(p + "/repeat", "controls can't repeat: hit testing ignores copies\(suffix)")
            }
            if n.type != .group, n.type != .control, n.children.isEmpty == false {
                warn(p + "/children", "only groups and controls have children\(suffix)")
            }

            var inner = context
            if let panel = n.panel { inner.panel = panel }
            if n.type == .control, n.inputNames.contains(Skin2Panel.toggleInput), n.id == nil || n.id != context.panel?.handleID {
                error(p, "\(Skin2Panel.toggleInput) belongs to a shelf's handle: the control its panel names in handle\(suffix)")
            }
            if n.type == .control {
                if context.control != nil { error(p, "a control inside a control is art, not a control\(suffix)") }
                inner.control = n
                inner.controlPointer = p
                inner.panel = nil
            }
            inner.hasRepeatingAncestor = context.hasRepeatingAncestor || (n.repeat?.count ?? 1) > 1
            for (i, child) in n.children.enumerated() {
                visit(child, pointer: "\(p)/children/\(i)", context: inner, doc: doc, ids: &ids, seenScreen: &seenScreen, suffix: suffix)
            }
        }

        mutating func checkPanel(_ panel: Skin2Panel, node n: Skin2Node, at p: String, context: Context, suffix: String) {
            if context.panel != nil { error(p + "/panel", "a panel can't be inside a panel\(suffix)") }
            if let first = panelSeen[panel.name] {
                error(p + "/panel/name", "panel name \"\(panel.name)\" is already used at \(first)\(suffix)")
            } else {
                panelSeen[panel.name] = p
            }
            for (i, name) in panel.needs.enumerated() where !Skin2Capabilities.isKnown(name) {
                error("\(p)/panel/needs/\(i)", "\"\(name)\" is not a capability\(suffix)")
            }
            guard n.panelCanBeShelf else { return }
            guard let id = panel.handleID else {
                error(p + "/panel/handle", "a shelf needs a handle: the #id of an action control in the group whose input is \(Skin2Panel.toggleInput)\(suffix)")
                return
            }
            var handle: Skin2Node?
            for child in n.children { child.preorder { if handle == nil, $0.id == id { handle = $0 } } }
            guard let handle, handle.type == .control else {
                error(p + "/panel/handle", "#\(id) is not a control inside this group\(suffix)")
                return
            }
            if handle.kind != .action || handle.inputNames != [Skin2Panel.toggleInput] {
                error(p + "/panel/handle", "#\(id) must be an action control whose input is \(Skin2Panel.toggleInput)\(suffix)")
            }
        }

        static func assetPathProblem(_ src: String) -> String? {
            if src.contains("://") || src.hasPrefix("data:") { return "no remote or inline URLs: src is a path under assets/" }
            if src.hasPrefix("/") || src.split(separator: "/").contains("..") || src.contains("\\") {
                return "src is a relative path under assets/, without .. or a leading /"
            }
            return nil
        }

        mutating func checkLengths(_ l: Skin2Layout, at p: String, suffix: String) {
            var noSafe: [(Skin2Length?, String)] = []
            for (i, f) in (l.frame ?? []).enumerated() { noSafe.append((f, "\(p)/frame/\(i)")) }
            for (name, s) in [("size", l.size), ("minSize", l.minSize), ("maxSize", l.maxSize)] {
                noSafe.append((s?.width, "\(p)/\(name)/width"))
                noSafe.append((s?.height, "\(p)/\(name)/height"))
            }
            for (length, lp) in noSafe where length?.usesSafeArea == true {
                error(lp, "safe is only allowed in offset and inset\(suffix)")
            }
        }

        mutating func checkPaintLengths(_ n: Skin2Node, at p: String, suffix: String) {
            var all: [(Skin2Length?, String)] = [(n.travel, p + "/travel"), (n.stack?.spacing, p + "/stack/spacing"),
                                                 (n.grid?.spacingX, p + "/grid/spacing"), (n.grid?.spacingY, p + "/grid/spacing"),
                                                 (n.repeat?.offset?.x, p + "/repeat/offset/x"), (n.repeat?.offset?.y, p + "/repeat/offset/y"),
                                                 (n.shape?.cornerRadius, p + "/shape/cornerRadius")]
            for l in n.hit?.extend?.all ?? [] { all.append((l, p + "/hit/extend")) }
            for (i, c) in (n.shape?.corners ?? []).enumerated() { all.append((c, "\(p)/shape/corners/\(i)")) }
            for (i, s) in n.strokes.enumerated() {
                all.append((s.width, "\(p)/strokes/\(i)/width"))
                for d in s.dash { all.append((d, "\(p)/strokes/\(i)/dash")) }
            }
            for (i, e) in n.effects.enumerated() {
                all.append((e.radius, "\(p)/effects/\(i)/radius"))
                all.append((e.spread, "\(p)/effects/\(i)/spread"))
                for o in e.offset { all.append((o, "\(p)/effects/\(i)/offset")) }
            }
            for (length, lp) in all where length?.usesSafeArea == true {
                error(lp, "safe is only allowed in offset and inset\(suffix)")
            }
        }

        mutating func checkControl(_ n: Skin2Node, at p: String, doc: Skin2Document, suffix: String) {
            guard let kind = n.kind else { return }
            if n.id == nil { error(p, "a control needs an id\(suffix)") }
            let names = n.inputNames
            // Display skins can surround the game picture of any host system.
            let gameTypes = doc.display == nil ? doc.gameTypes : []
            if case .directions? = n.input, kind != .dpad {
                error(p + "/input", "only a d-pad takes {up, down, left, right}\(suffix)")
            }
            if kind == .dpad, n.input.map({ if case .directions = $0 { return false } else { return true } }) ?? true {
                error(p + "/input", "a d-pad's input is {\"up\", \"down\", \"left\", \"right\"}\(suffix)")
            }
            if names.isEmpty { error(p, "a control needs input or inputs\(suffix)") }

            // Semantic inputs (dotted names): from the registry. Momentary ones on a button or a trigger; a
            // two-position one alone on a switch, which takes nothing else.
            let semantic = n.semanticInputs
            for name in semantic {
                guard let entry = Skin2SemanticInputs.entry(name) else {
                    error(p, "\"\(name)\" is not a semantic input (\(Skin2SemanticInputs.all.map(\.name).joined(separator: ", ")))\(suffix)")
                    continue
                }
                if entry.kind == .twoPosition {
                    if kind != .toggleSwitch {
                        error(p, "\"\(name)\" is a two-position switch: put it on a switch control, not a \(kind.rawValue)\(suffix)")
                    }
                } else if kind == .toggleSwitch {
                    error(p, "\"\(name)\" is momentary: put it on a button, not a switch\(suffix)")
                } else if kind != .button, kind != .trigger {
                    error(p, "\"\(name)\" is a semantic input: put it on a button or a trigger, not a \(kind.rawValue)\(suffix)")
                }
            }
            if kind == .toggleSwitch {
                let switches = names.filter { Skin2SemanticInputs.entry($0)?.kind == .twoPosition }
                if names.count != 1 || switches.count != 1 {
                    error(p + "/input", "a switch takes exactly one two-position input (\(Skin2SemanticInputs.all.filter { $0.kind == .twoPosition }.map(\.name).joined(separator: ", ")))\(suffix)")
                }
                return
            }
            if n.states["on"] != nil { error(p + "/states/on", "only a switch has the on state\(suffix)") }
            if !semantic.isEmpty, kind != .button, kind != .trigger { return }

            switch kind {
            case .touchSurface:
                for name in names where !Skin2Inputs.touchSurface.contains(name) {
                    error(p, "a touch surface takes \(Skin2Inputs.touchSurface.sorted().joined(separator: ", ")), not \"\(name)\"\(suffix)")
                }
            case .action:
                if names.count != 1 { error(p, "an action control fires exactly one app action\(suffix)") }
                for name in names where !Skin2Inputs.actions.contains(name) {
                    error(p, "\"\(name)\" is not an app action (\(Skin2Inputs.actions.sorted().joined(separator: ", ")))\(suffix)")
                }
            case .toggleSwitch:
                break
            case .button, .trigger, .dpad, .thumbstick:
                for gt in gameTypes {
                    guard let system = Skin2Inputs.inputs(forGameType: gt) else { continue }
                    for name in names where !system.contains(name) && !Skin2Inputs.common.contains(name) && !Skin2Inputs.actions.contains(name)
                        && !Skin2SemanticInputs.isSemantic(name) {
                        error(p, "\"\(name)\" is not an input of game type \(gt)\(suffix)")
                    }
                }
            }

            // A thumbstick's click (6.1): a classic input of the game type, sent by the stick's press.
            if let click = n.click {
                if kind != .thumbstick {
                    error(p + "/click", "click belongs to a thumbstick: a \(kind.rawValue) lists its inputs in input or inputs\(suffix)")
                } else {
                    if click.isEmpty { error(p + "/click", "click names an input, like l3 or r3\(suffix)") }
                    if names.contains(click) { error(p + "/click", "click \"\(click)\" is also one of the stick's axes\(suffix)") }
                    for gt in gameTypes {
                        guard let system = Skin2Inputs.inputs(forGameType: gt) else { continue }
                        if !click.isEmpty, !system.contains(click), !Skin2Inputs.common.contains(click), !Skin2Inputs.actions.contains(click) {
                            error(p + "/click", "\"\(click)\" is not an input of game type \(gt)\(suffix)")
                        }
                    }
                }
            }

            // States: names per kind, targets inside this control.
            var inner: [String: Skin2Node] = [:]
            for child in n.children { child.preorder { if let id = $0.id { inner[id] = $0 } } }
            var knobs = 0
            for child in n.children { child.preorder { if $0.role == .knob { knobs += 1 } } }
            if kind == .thumbstick, knobs == 0 { warn(p, "a thumbstick has no role: knob child to move\(suffix)") }
            for (name, state) in n.states.sorted(by: { $0.key < $1.key }) {
                let sp = Skin2Pointer.appending(p + "/states", name)
                if name.hasPrefix("pressed."), kind != .dpad { error(sp, "per-direction states are for d-pads\(suffix)") }
                for (i, patch) in state.patch.enumerated() {
                    guard let (id, copy) = patch.targetID else { continue }
                    let tp = "\(sp)/patch/\(i)/target"
                    guard let target = inner[id] else {
                        error(tp, "#\(id) is not inside this control\(suffix)")
                        continue
                    }
                    if let copy {
                        let count = target.repeat?.count ?? 1
                        if copy >= count { error(tp, "#\(id) has \(count) cop\(count == 1 ? "y" : "ies"); [\(copy)] is out of range\(suffix)") }
                    }
                }
            }
        }

        // MARK: Image limits (section 11)

        /// Every raster image is at most `maxImageSide` px on a side and all together decode to at most
        /// `maxImageBytes` (4 bytes a pixel, each file once however often it is used). PDF and SVG have no pixel
        /// size and are not measured.
        mutating func checkImages(_ read: AssetReader) {
            var seen: Set<String> = []
            var total = 0
            var largest: (src: String, bytes: Int, width: Int, height: Int)?
            for (src, pointer) in sources where seen.insert(src).inserted {
                let name = "assets/" + src
                guard let data = read(src) else {
                    error(pointer, "\(name) is not in the bundle")
                    continue
                }
                guard let size = Skin2ImageProbe.pixelSize(of: data) else {
                    if !Skin2ImageProbe.isVector(path: src) {
                        warn(pointer, "could not read the size of \(name); images are PNG, JPEG, GIF, PDF or SVG, and its size limits were not checked")
                    }
                    continue
                }
                if max(size.width, size.height) > maxImageSide {
                    error(pointer, "\(name) is \(size.width) × \(size.height) px; the longest side may be \(maxImageSide) px")
                    // Already an error. Headers can claim sizes up to 2³¹ px a side, whose byte count overflows,
                    // so an oversized image is left out of the total rather than multiplied.
                    continue
                }
                // Both sides are at most maxImageSide here, so this is at most maxImageSide² × 4 bytes.
                let bytes = size.width * size.height * 4
                total += bytes
                if bytes > (largest?.bytes ?? 0) { largest = (src, bytes, size.width, size.height) }
            }
            if total > maxImageBytes, let largest {
                error("", "the skin's images decode to \(Self.megabytes(total)) MB; the limit is \(maxImageBytes / 1_048_576) MB "
                    + "(largest: assets/\(largest.src), \(largest.width) × \(largest.height) px, \(Self.megabytes(largest.bytes)) MB)")
            }
        }

        static func megabytes(_ bytes: Int) -> String { String(format: "%.2f", Double(bytes) / 1_048_576) }

        // MARK: Layout on the bake trait sets

        mutating func checkLayout(_ doc: Skin2Document, label: String, hitOverlapPolicy: HitOverlapPolicy) {
            let suffix = label.isEmpty ? "" : ", \(label)"
            var reportedPairs: Set<[String]> = []
            var reportedSmall: Set<String> = []
            var reportedHandles: Set<String> = []
            // Shelves open independently. The panel limit bounds the number of flag sets to 64.
            guard doc.panels.count <= Skin2Panel.maxPanels else { return }
            var shelfNames: [String] = []
            doc.root.preorder { if let panel = $0.panel, $0.panelCanBeShelf { shelfNames.append(panel.name) } }
            let names = Array(Set(shelfNames)).sorted()
            let capabilities = doc.mentionedCapabilities
            var situations: [(capabilities: Set<String>, flags: Set<String>, label: String)] = []
            let hostFlags: [Set<String>] = doc.display == nil ? [[]] : [[], ["tv.shelf"], ["tv.wide"], ["tv.shelf", "tv.wide"]]
            for mask in 0..<(1 << names.count) {
                let open = names.enumerated().compactMap { mask & (1 << $0.offset) == 0 ? nil : $0.element }
                let flags = Set(open.map { "\(Skin2Panel.flagPrefix)\($0).open" })
                let label = open.isEmpty ? "" : ", open shelves: " + open.joined(separator: ", ")
                for enabled in hostFlags {
                    let hostLabel = enabled.isEmpty ? "" : ", flags: " + enabled.sorted().joined(separator: ", ")
                    situations.append(([], flags.union(enabled), hostLabel + label))
                    if !capabilities.isEmpty {
                        situations.append((capabilities, flags.union(enabled), ", capabilities on" + hostLabel + label))
                    }
                }
            }
            let traits = doc.display == nil ? Skin2TraitSet.sets(for: doc) : Skin2TraitSet.displayCanvases
            for base in traits { for situation in situations {
                var environment = base.environment
                environment.capabilities = situation.capabilities
                environment.flags = situation.flags
                let trait = (name: base.name + situation.label, environment: environment)
                let r = Skin2Resolver.resolve(doc, in: trait.environment)
                for w in r.warnings { error(w.pointer, "\(w.message) (\(trait.name)\(suffix))") }
                for panel in r.panels where panel.presentation == .shelf {
                    guard let handle = r.controls.first(where: { $0.panelName == panel.panel.name && $0.id == panel.panel.handleID }),
                          let hit = handle.hitFrame else { continue }
                    let side = Skin2Provided.minimumControl
                    if hit.width < side.width - 0.0001 || hit.height < side.height - 0.0001, reportedHandles.insert(handle.pointer + "size").inserted {
                        error(handle.pointer, "the handle #\(handle.id ?? "?") takes touches in \(Self.points(hit.width)) × \(Self.points(hit.height)) pt; a shelf's handle needs at least \(Int(side.width)) × \(Int(side.height)) pt (\(trait.name)\(suffix))")
                    }
                    if !panel.handleReachable, reportedHandles.insert(handle.pointer + "safe").inserted {
                        error(handle.pointer, "the handle #\(handle.id ?? "?") is outside the safe area on \(trait.name)\(suffix): the player could not reach it")
                    }
                }
                let controls = r.controls.filter { $0.node.kind != .touchSurface }
                for (i, a) in controls.enumerated() {
                    guard let ha = a.hitFrame else { continue }
                    for b in controls[(i + 1)...] {
                        guard let hb = b.hitFrame, ha.overlaps(hb) else { continue }
                        let pair = [a.pointer, b.pointer]
                        guard reportedPairs.insert(pair).inserted else { continue }
                        add(Skin2Issue(hitOverlapPolicy == .reject ? .error : .warning, a.pointer, "hit frame of #\(a.id ?? "?") overlaps #\(b.id ?? "?") on \(trait.name)\(suffix)"))
                    }
                }
                for c in r.controls {
                    let side = min(c.exactFrame.width, c.exactFrame.height) / r.unit
                    if side < minimumControlSide - 0.0001, reportedSmall.insert(c.pointer).inserted {
                        warn(c.pointer, "#\(c.id ?? "?") is \(String(format: "%.1f", side)) pt on its short side at unit 1; controls should be at least \(Int(minimumControlSide)) pt (\(trait.name)\(suffix))")
                    }
                }
            } }
        }

        static func points(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
    }
}
