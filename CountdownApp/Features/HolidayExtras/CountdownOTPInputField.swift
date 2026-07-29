import SwiftUI
import UIKit

struct CountdownOTPInputField: View {
    @Binding var text: String
    var maxDigits = 6
    var showsError = false
    var isEnabled = true
    var onSubmit: ((String) -> Void)?

    @State private var isFocused = false

    private let cellHeight: CGFloat = 58

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = geometry.size.width < 340 ? 7 : 10
            let availableCellWidth = (
                geometry.size.width
                    - spacing * CGFloat(maxDigits - 1)
            ) / CGFloat(maxDigits)
            let cellWidth = min(50, max(38, availableCellWidth))
            let totalWidth = cellWidth * CGFloat(maxDigits)
                + spacing * CGFloat(maxDigits - 1)

            ZStack(alignment: .leading) {
                HStack(spacing: spacing) {
                    ForEach(0..<maxDigits, id: \.self) { index in
                        Color.clear
                            .frame(width: cellWidth, height: cellHeight)
                            .glassEffect(
                                .regular,
                                in: .rect(cornerRadius: 15)
                            )
                            .overlay {
                                RoundedRectangle(
                                    cornerRadius: 15,
                                    style: .continuous
                                )
                                .strokeBorder(
                                    borderColor(for: index),
                                    lineWidth: showsError ? 1.7 : 1.4
                                )
                            }
                    }
                }
                .allowsHitTesting(false)

                CountdownOTPTextFieldRepresentable(
                    text: $text,
                    maxDigits: maxDigits,
                    cellWidth: cellWidth,
                    cellHeight: cellHeight,
                    cellSpacing: spacing,
                    isEnabled: isEnabled,
                    onFocusChange: { isFocused = $0 },
                    onSubmit: onSubmit
                )
                .frame(width: totalWidth, height: cellHeight)
            }
            .frame(width: totalWidth, height: cellHeight)
            .frame(maxWidth: .infinity)
        }
        .frame(height: cellHeight)
    }

    private func borderColor(for index: Int) -> Color {
        if showsError {
            return .red.opacity(0.82)
        }
        if isFocused, index == min(text.count, maxDigits - 1) {
            return .primary.opacity(0.42)
        }
        return .white.opacity(0.14)
    }
}

private struct CountdownOTPTextFieldRepresentable: UIViewRepresentable {
    @Binding var text: String
    let maxDigits: Int
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let cellSpacing: CGFloat
    let isEnabled: Bool
    let onFocusChange: (Bool) -> Void
    let onSubmit: ((String) -> Void)?

    func makeUIView(context: Context) -> CountdownOTPUITextField {
        let field = CountdownOTPUITextField(
            maxDigits: maxDigits,
            cellWidth: cellWidth,
            cellHeight: cellHeight,
            cellSpacing: cellSpacing
        )
        field.delegate = context.coordinator
        field.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textDidChange(_:)),
            for: .editingChanged
        )
        field.keyboardType = .numberPad
        field.textColor = .label
        field.tintColor = .label
        field.textContentType = .oneTimeCode
        field.autocorrectionType = .no
        field.backgroundColor = .clear
        field.accessibilityIdentifier = "holiday-extras-code"
        field.accessibilityLabel = "6-digit verification code"
        field.text = context.coordinator.currentText
        field.applyStyle()

        Task { @MainActor in
            field.becomeFirstResponder()
        }
        return field
    }

    func updateUIView(
        _ uiView: CountdownOTPUITextField,
        context: Context
    ) {
        context.coordinator.parent = self
        uiView.isEnabled = isEnabled
        context.coordinator.synchronizeExternalText(text, in: uiView)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: CountdownOTPTextFieldRepresentable
        private(set) var currentText: String
        private var submittedCode: String?

        init(_ parent: CountdownOTPTextFieldRepresentable) {
            self.parent = parent
            currentText = parent.text
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let nextValue: String
            if string.isEmpty {
                nextValue = String(currentText.dropLast())
            } else {
                let digits = string.filter(\.isNumber)
                if digits.count >= parent.maxDigits {
                    nextValue = String(digits.prefix(parent.maxDigits))
                } else {
                    nextValue = String(
                        (currentText + digits).prefix(parent.maxDigits)
                    )
                }
            }
            update(textField, with: nextValue)
            return false
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            parent.onFocusChange(true)
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            parent.onFocusChange(false)
        }

        @objc
        func textDidChange(_ textField: UITextField) {
            let filtered = String(
                (textField.text ?? "")
                    .filter(\.isNumber)
                    .prefix(parent.maxDigits)
            )
            update(textField, with: filtered)
        }

        func synchronizeExternalText(
            _ value: String,
            in textField: CountdownOTPUITextField
        ) {
            // SwiftUI can render an earlier Binding value between rapid
            // keystrokes. Keep the native field authoritative while it is
            // being edited so fast entry, paste and one-time-code autofill
            // cannot lose digits.
            if !textField.isFirstResponder, value != currentText {
                currentText = String(
                    value.filter(\.isNumber).prefix(parent.maxDigits)
                )
            }

            if textField.text != currentText {
                textField.text = currentText
            }
            textField.applyStyle()
            textField.positionCursorAtEnd()

            if currentText.count < parent.maxDigits {
                submittedCode = nil
            }
        }

        private func update(
            _ textField: UITextField,
            with value: String
        ) {
            currentText = value
            parent.text = value
            if textField.text != value {
                textField.text = value
            }
            if let otpTextField = textField as? CountdownOTPUITextField {
                otpTextField.applyStyle()
                otpTextField.positionCursorAtEnd()
            }

            if value.count < parent.maxDigits {
                submittedCode = nil
            } else if submittedCode != value {
                submittedCode = value
                parent.onSubmit?(value)
            }
        }
    }
}

private final class CountdownOTPUITextField: UITextField {
    private let maxDigits: Int
    private let cellWidth: CGFloat
    private let cellHeight: CGFloat
    private let cellSpacing: CGFloat
    private let fontSize: CGFloat = 28

    private lazy var styledFont: UIFont = {
        let base = UIFont.monospacedDigitSystemFont(
            ofSize: fontSize,
            weight: .bold
        )
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else {
            return base
        }
        return UIFont(descriptor: descriptor, size: fontSize)
    }()

    private var digitAdvance: CGFloat {
        ("0" as NSString).size(
            withAttributes: [.font: styledFont]
        ).width
    }

    private var textLeadingInset: CGFloat {
        max(0, (cellWidth - digitAdvance) / 2)
    }

    private var interDigitKern: CGFloat {
        max(0, cellWidth + cellSpacing - digitAdvance)
    }

    init(
        maxDigits: Int,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        cellSpacing: CGFloat
    ) {
        self.maxDigits = maxDigits
        self.cellWidth = cellWidth
        self.cellHeight = cellHeight
        self.cellSpacing = cellSpacing
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: cellHeight)
    }

    func applyStyle() {
        guard let current = text, !current.isEmpty else {
            attributedText = nil
            return
        }

        let attributed = NSMutableAttributedString(
            string: String(current.prefix(maxDigits)),
            attributes: [
                .font: styledFont,
                .foregroundColor: UIColor.label,
            ]
        )
        let length = attributed.length
        if length > 1 {
            attributed.addAttribute(
                .kern,
                value: interDigitKern,
                range: NSRange(location: 0, length: length - 1)
            )
        }
        attributedText = attributed
    }

    func positionCursorAtEnd() {
        selectedTextRange = textRange(
            from: endOfDocument,
            to: endOfDocument
        )
    }

    override func caretRect(for position: UITextPosition) -> CGRect {
        .zero
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(
            by: UIEdgeInsets(
                top: 0,
                left: textLeadingInset,
                bottom: 0,
                right: 0
            )
        )
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        textRect(forBounds: bounds)
    }
}
