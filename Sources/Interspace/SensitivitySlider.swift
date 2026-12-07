import AppKit

/// The swipe sensitivity, as a slider inside the menu of the icon. It works only with Instant, so it is
/// off while macOS does the transition.
final class SensitivitySliderView: NSView {
    private let settings: AppSettings
    private let slider: NSSlider

    init(settings: AppSettings) {
        self.settings = settings
        slider = NSSlider(
            value: settings.sensitivity,
            minValue: AppSettings.sensitivityRange.lowerBound,
            maxValue: AppSettings.sensitivityRange.upperBound,
            target: nil,
            action: nil
        )
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 28))

        slider.target = self
        slider.action = #selector(changed(_:))
        slider.isContinuous = true
        slider.controlSize = .small
        slider.isEnabled = settings.transition.isCustom
        slider.toolTip = "How far a swipe goes for the same finger travel. Set high, one swipe passes several spaces."
        slider.setAccessibilityLabel("Swipe Sensitivity")
        slider.translatesAutoresizingMaskIntoConstraints = false
        addSubview(slider)

        // The same inset as the titles of the menu items.
        NSLayoutConstraint.activate([
            slider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            slider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            slider.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    @objc private func changed(_ sender: NSSlider) {
        settings.sensitivity = sender.doubleValue
    }
}
