#if os(iOS) || os(tvOS)
import SkinKit2Core
import SkinKit2Render
import SwiftUI
import UIKit

/// Only resolved panel controls participate in the focus system. The art has no focus or input targets.
struct Skin2PanelFocusOverlay: View {
    let tester: Skin2HitTester
    let resolution: Skin2Resolution
    let onInput: (Skin2InputEvent) -> Void
    let onStateChange: (String, Skin2ControlState) -> Void
    let onDetach: () -> Void
    let onToggle: (String) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(tester.controls.reversed(), id: \.id) { control in
                if control.kind.supportsDisplayPanelFocus {
                    target(for: control)
                        .frame(width: control.hitFrame.width, height: control.hitFrame.height)
                        .position(x: control.hitFrame.midX, y: control.hitFrame.midY)
                }
            }
        }
    }

    /// A semantic input's English label; a switch adds the position the app reports ("Left Difficulty, A").
    private func semanticLabel(_ name: String) -> String? {
        guard let entry = Skin2SemanticInputs.entry(name) else { return nil }
        guard let positions = entry.positions, let on = resolution.environment.switches[name] else { return entry.label }
        return "\(entry.label), \(on ? positions.on : positions.off)"
    }

    private func target(for control: Skin2HitTester.Control) -> some View {
        let panel = resolution.panels.first { $0.panel.name == control.togglesPanel }
        let label = panel.map { "\($0.panel.label ?? $0.panel.name), \($0.isOpen ? "open" : "closed")" }
            ?? control.inputs.first.flatMap(semanticLabel)
            ?? control.id
        return Skin2PanelFocusTarget(control: control, label: label, onInput: onInput, onStateChange: onStateChange,
                                   onDetach: onDetach, onToggle: onToggle)
    }
}

private struct Skin2PanelFocusTarget: UIViewRepresentable {
    let control: Skin2HitTester.Control
    let label: String
    let onInput: (Skin2InputEvent) -> Void
    let onStateChange: (String, Skin2ControlState) -> Void
    let onDetach: () -> Void
    let onToggle: (String) -> Void

    func makeUIView(context: Context) -> Skin2PanelFocusButton {
        Skin2PanelFocusButton()
    }

    func updateUIView(_ view: Skin2PanelFocusButton, context: Context) {
        view.configure(control: control, label: label, onInput: onInput, onStateChange: onStateChange,
                       onDetach: onDetach, onToggle: onToggle)
    }

    static func dismantleUIView(_ view: Skin2PanelFocusButton, coordinator: ()) {
        view.detach()
    }
}

final class Skin2PanelFocusButton: UIButton {
    private var control: Skin2HitTester.Control?
    private var onInput: ((Skin2InputEvent) -> Void)?
    private var onStateChange: ((String, Skin2ControlState) -> Void)?
    private var onDetach: (() -> Void)?
    private var onToggle: ((String) -> Void)?
    // A press keeps the control and sink that started it, even if this view is configured again.
    private var finishPress: ((_ activate: Bool, _ detached: Bool) -> Void)?

    init() {
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityTraits.insert(.button)
        layer.cornerRadius = 8
        layer.borderColor = UIColor.white.cgColor
        #if os(iOS)
        addTarget(self, action: #selector(beginPress), for: .touchDown)
        addTarget(self, action: #selector(completePress), for: .touchUpInside)
        addTarget(self, action: #selector(cancelPress), for: [.touchCancel, .touchUpOutside])
        #endif
    }

    required init?(coder: NSCoder) { nil }

    override var canBecomeFocused: Bool { !isHidden && isEnabled }

    func configure(control: Skin2HitTester.Control, label: String, onInput: @escaping (Skin2InputEvent) -> Void,
                   onStateChange: @escaping (String, Skin2ControlState) -> Void, onDetach: @escaping () -> Void,
                   onToggle: @escaping (String) -> Void) {
        if self.control?.kind != control.kind || self.control?.inputs != control.inputs ||
            self.control?.togglesPanel != control.togglesPanel {
            cancelPress()
        }
        self.control = control
        self.onInput = onInput
        self.onStateChange = onStateChange
        self.onDetach = onDetach
        self.onToggle = onToggle
        accessibilityLabel = label
        accessibilityIdentifier = control.id
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        if context.previouslyFocusedView === self && context.nextFocusedView !== self { cancelPress() }
        layer.borderWidth = context.nextFocusedView === self ? 5 : 0
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) { beginPress() }
        super.pressesBegan(presses.filter { $0.type != .select }, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) { completePress() }
        super.pressesEnded(presses.filter { $0.type != .select }, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if presses.contains(where: { $0.type == .select }) { cancelPress() }
        super.pressesCancelled(presses.filter { $0.type != .select }, with: event)
    }

    override func accessibilityActivate() -> Bool {
        beginPress()
        completePress()
        return true
    }

    @objc func beginPress() {
        guard finishPress == nil, let control else { return }
        backgroundColor = UIColor.white.withAlphaComponent(0.18)
        let onStateChange = onStateChange
        let onInput = onInput
        let onDetach = onDetach
        let onToggle = onToggle
        let pressed = Skin2ControlState(pressed: true)
        finishPress = { activate, detached in
            let released = Skin2ControlState()
            onStateChange?(control.id, released)
            if let shelf = control.togglesPanel {
                if activate { onToggle?(shelf) }
            } else {
                onInput?(Skin2InputEvent(control: control, state: released, inputs: []))
            }
            if detached { onDetach?() }
        }
        onStateChange?(control.id, pressed)
        if control.togglesPanel == nil {
            onInput?(Skin2InputEvent(control: control, state: pressed, inputs: Skin2HitTester.inputs(for: control, state: pressed)))
        }
    }

    @objc private func completePress() { endPress(activate: true) }

    @objc func cancelPress() { endPress(activate: false) }

    func detach() { endPress(activate: false, detached: true) }

    private func endPress(activate: Bool, detached: Bool = false) {
        let finish = finishPress
        finishPress = nil
        backgroundColor = .clear
        finish?(activate, detached)
    }
}
#endif
