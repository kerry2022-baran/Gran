import UIKit

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> UIColor {
    return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                   blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func label(_ string: String, _ size: CGFloat, _ frame: CGRect, _ style: String = "Medium",
           _ color: UIColor = .white) -> UILabel {
    let view = UILabel(frame: frame)
    view.text = string.lowercased()
    view.font = UIFont(name: "Onest-" + style, size: size) ?? .systemFont(ofSize: size)
    view.textColor = color
    view.textAlignment = .center
    view.adjustsFontSizeToFitWidth = true
    return view
}

func glass(_ frame: CGRect, radius: CGFloat) -> UIVisualEffectView {
    let view = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    view.frame = frame
    view.layer.cornerRadius = radius
    view.layer.borderWidth = 0.7
    view.layer.borderColor = UIColor(white: 1, alpha: 0.28).cgColor
    view.clipsToBounds = true
    return view
}

final class Button: UIControl {
    private var run: () -> Void = {}
    convenience init(_ string: String, frame: CGRect, colors: [UIColor], run: @escaping () -> Void) {
        self.init(frame: frame)
        self.run = run
        let fill = CAGradientLayer()
        fill.frame = bounds
        fill.colors = colors.map { $0.cgColor }
        fill.startPoint = CGPoint(x: 0, y: 0.5)
        fill.endPoint = CGPoint(x: 1, y: 0.5)
        fill.cornerRadius = bounds.height / 2
        layer.addSublayer(fill)
        addSubview(label(string, 17, bounds.insetBy(dx: 8, dy: 0), "Bold"))
        subviews.last?.isUserInteractionEnabled = false
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    @objc private func tapped() { run() }
    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.5, initialSpringVelocity: 0.6,
                           options: .allowUserInteraction, animations: {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
            })
        }
    }
}

struct Skin {
    let name: String
    let color: UIColor
    let price: Int
    static let all = [Skin(name: "сталь", color: rgb(0xAEB5B5), price: 0),
                      Skin(name: "графит", color: rgb(0x555A5B), price: 50),
                      Skin(name: "керамика", color: rgb(0xD2CCC0), price: 150),
                      Skin(name: "бронза", color: rgb(0x8B7660), price: 400)]
}

/// Real results only: everything starts at zero.
enum Save {
    static func int(_ key: String) -> Int { return UserDefaults.standard.integer(forKey: "gran." + key) }
    static func set(_ key: String, _ value: Int) { UserDefaults.standard.set(value, forKey: "gran." + key) }
    static func owns(_ i: Int) -> Bool { return i == 0 || int("own\(i)") == 1 }
}
