import UIKit
import SceneKit

final class GameViewController: UIViewController {
    private let world = World()
    private let sky = CAGradientLayer()
    private let sceneView = SCNView()
    private let hud = UIView()
    private var score = UILabel(), crystals = UILabel(), status = UILabel()
    private var panel: UIView?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var shownBiome = -1
    private var swiped = false
    private var built = false
    private let warm = [rgb(0x777B7B), rgb(0xB8B8B0)]
    private let cool = [rgb(0x343838), rgb(0x666A68)]

    override var preferredStatusBarStyle: UIStatusBarStyle { return .lightContent }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !built else { return }
        built = true
        sky.frame = view.bounds
        view.layer.addSublayer(sky)
        sceneView.frame = view.bounds
        sceneView.scene = world.scene
        sceneView.pointOfView = world.camera
        sceneView.backgroundColor = .clear
        sceneView.antialiasingMode = .multisampling2X
        sceneView.isPlaying = true
        view.addSubview(sceneView)
        buildHUD()
        view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(swipe(_:))))
        world.onCrash = { [weak self] in self?.crashed() }
        NotificationCenter.default.addObserver(self, selector: #selector(pause),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link?.add(to: .main, forMode: .common)
        showMenu()
    }

    private func buildHUD() {
        let w = view.bounds.width
        hud.frame = CGRect(x: 0, y: 28, width: w, height: 90)
        let left = glass(CGRect(x: 16, y: 0, width: 130, height: 48), radius: 24)
        score = label("0 м", 20, left.bounds, "Bold")
        left.contentView.addSubview(score)
        let middle = glass(CGRect(x: 156, y: 0, width: 100, height: 48), radius: 24)
        crystals = label("◆ 0", 18, middle.bounds, "Bold")
        middle.contentView.addSubview(crystals)
        status = label("", 14, CGRect(x: 20, y: 56, width: w - 40, height: 20))
        let stop = Button("ii", frame: CGRect(x: w - 64, y: 0, width: 48, height: 48), colors: cool) { [weak self] in self?.pause() }
        [left, middle, status, stop].forEach { hud.addSubview($0) }
        view.addSubview(hud)
    }

    private func aim(_ position: SCNVector3, _ tilt: Float, duration: Double) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        world.camera.position = position
        world.camera.eulerAngles = SCNVector3(tilt, 0, 0)
        SCNTransaction.commit()
    }

    /// Glass sheet shared by the menu, shop, pause and results.
    private func sheet(_ heading: String, _ lines: [String], height: CGFloat) -> UIView {
        dismissSheet()
        let card = glass(CGRect(x: 16, y: view.bounds.height - height - 16, width: view.bounds.width - 32, height: height), radius: 36)
        let w = card.bounds.width
        card.contentView.addSubview(label(heading, 40, CGRect(x: 16, y: 18, width: w - 32, height: 50), "Bold"))
        for (i, line) in lines.enumerated() {
            card.contentView.addSubview(label(line, 15, CGRect(x: 16, y: 74 + CGFloat(i) * 24, width: w - 32, height: 20),
                                              "Medium", UIColor(white: 1, alpha: 0.72)))
        }
        view.addSubview(card)
        panel = card
        card.transform = CGAffineTransform(translationX: 0, y: 120).scaledBy(x: 0.85, y: 0.85)
        card.alpha = 0
        UIView.animate(withDuration: 0.7, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4,
                       options: .allowUserInteraction, animations: { card.transform = .identity; card.alpha = 1 })
        return card.contentView
    }

    private func button(_ name: String, _ row: CGFloat, in box: UIView, _ colors: [UIColor], _ run: @escaping () -> Void) {
        let h = box.superview?.bounds.height ?? 0
        let w = box.superview?.bounds.width ?? 0
        box.addSubview(Button(name, frame: CGRect(x: 20, y: h - 70 - row * 62, width: w - 40, height: 52), colors: colors, run: run))
    }

    private func dismissSheet() {
        guard let old = panel else { return }
        panel = nil
        old.isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.25, animations: {
            old.alpha = 0
            old.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }, completion: { _ in old.removeFromSuperview() })
    }

    private func showMenu() {
        world.reset()
        hud.isHidden = true
        aim(SCNVector3(Float(0), 1.2, 4.2), -0.3, duration: 1)
        let box = sheet("грань", ["рекорд: \(Save.int("best")) м", "кристаллы: \(Save.int("gems")),  забеги: \(Save.int("runs"))",
                                  "свайпы: в стороны, вверх и вниз"], height: 290)
        button("играть", 1, in: box, warm) { [weak self] in self?.start() }
        button("сферы", 0, in: box, cool) { [weak self] in self?.shop() }
    }

    private func shop() {
        aim(SCNVector3(Float(0), 1.2, 4.2), -0.52, duration: 0.6)
        let box = sheet("сферы", ["кристаллы: \(Save.int("gems"))"], height: 440)
        for (i, skin) in Skin.all.enumerated() {
            let state = Save.int("skin") == i ? "выбрана" : Save.owns(i) ? "выбрать" : "◆ \(skin.price)"
            let dark = skin.color.withAlphaComponent(0.55)
            button("\(skin.name):  \(state)", CGFloat(4 - i), in: box, [skin.color, dark]) { [weak self] in
                if !Save.owns(i) {
                    guard Save.int("gems") >= skin.price else { return }
                    Save.set("gems", Save.int("gems") - skin.price)
                    Save.set("own\(i)", 1)
                }
                Save.set("skin", i)
                self?.world.reset()
                self?.shop()
            }
        }
        button("назад", 0, in: box, cool) { [weak self] in self?.showMenu() }
    }

    private func start() {
        dismissSheet()
        world.reset()
        hud.isHidden = false
        aim(SCNVector3(Float(0), 3.3, 5.6), -0.34, duration: 0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.world.running = true }
    }

    @objc private func pause() {
        guard world.running else { return }
        world.running = false
        let box = sheet("пауза", ["\(Int(world.distance)) м"], height: 250)
        button("продолжить", 1, in: box, warm) { [weak self] in
            self?.dismissSheet()
            self?.world.running = true
        }
        button("в меню", 0, in: box, cool) { [weak self] in self?.showMenu() }
    }

    private func crashed() {
        let metres = Int(world.distance)
        let record = metres > Save.int("best")
        if record { Save.set("best", metres) }
        Save.set("gems", Save.int("gems") + world.gems)
        Save.set("runs", Save.int("runs") + 1)

        let flash = UIView(frame: view.bounds)
        flash.backgroundColor = World.biomes[world.biome].danger
        flash.isUserInteractionEnabled = false
        view.addSubview(flash)
        UIView.animate(withDuration: 0.5, animations: { flash.alpha = 0 }, completion: { _ in flash.removeFromSuperview() })
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -18, 15, -10, 6, 0]
        sceneView.layer.add(shake, forKey: "shake")

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self = self else { return }
            self.hud.isHidden = true
            let box = self.sheet("\(metres) м", [record ? "новый рекорд!" : "рекорд: \(Save.int("best")) м",
                                                 "собрано кристаллов: \(self.world.gems)"], height: 280)
            self.button("ещё раз", 1, in: box, self.warm) { [weak self] in self?.start() }
            self.button("в меню", 0, in: box, self.cool) { [weak self] in self?.showMenu() }
        }
    }

    @objc private func swipe(_ g: UIPanGestureRecognizer) {
        if g.state == .began { swiped = false }
        guard world.running, !swiped else { return }
        let t = g.translation(in: view)
        guard max(abs(t.x), abs(t.y)) > 22 else { return }
        swiped = true
        if abs(t.x) > abs(t.y) { world.move(t.x > 0 ? 1 : -1) }
        else if t.y < 0 { world.jump() }
        else { world.duck() }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = last == 0 ? 0 : min(1.0 / 30, link.timestamp - last)
        last = link.timestamp
        world.step(Float(dt))
        score.text = "\(Int(world.distance)) м"
        crystals.text = "◆ \(world.gems)"
        let bonus = [world.shield ? "щит" : "", world.magnetTime > 0 ? "магнит \(Int(world.magnetTime) + 1)" : ""]
            .filter { !$0.isEmpty }.joined(separator: ",  ")
        status.text = bonus.isEmpty ? World.biomes[world.biome].name : bonus
        if shownBiome != world.biome {
            shownBiome = world.biome
            let colors = World.biomes[world.biome].sky.map { $0.cgColor }
            let fade = CABasicAnimation(keyPath: "colors")
            fade.fromValue = sky.colors
            fade.duration = 2
            sky.colors = colors
            sky.add(fade, forKey: "fade")
        }
    }
}
