import SwiftUI

@main
struct RealtimeEdgeCamApp: App {
    var body: some Scene {
        WindowGroup {
            DashboardView()
                .preferredColorScheme(.dark)
        }
    }
}

private let panel = Color(red: 0.07, green: 0.12, blue: 0.18)
private let ink = Color(red: 0.04, green: 0.07, blue: 0.11)
private let signal = Color(red: 0.31, green: 0.93, blue: 0.78)

struct DashboardView: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 0.17, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                sourceControls
                if let notice = model.notice {
                    Text(notice).font(.caption).foregroundStyle(.yellow)
                }
                if !model.isCamera { sceneControls }
                decisionStrip
                framePanels
                steering
                Label("端末内処理 · 外部送信なし · 実機制御なし", systemImage: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 500)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
        }
        .background(ink.ignoresSafeArea())
        .onAppear { model.setActive(scenePhase == .active) }
        .onDisappear { model.setActive(false) }
        .onChange(of: scenePhase) { phase in model.setActive(phase == .active) }
        .onReceive(clock) { _ in model.tick() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "viewfinder")
                .font(.system(size: 25, weight: .semibold))
                .foregroundStyle(signal)
                .frame(width: 44, height: 44)
                .background(panel, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("RealtimeEdgeCam").font(.title2.bold())
                Text("A-1  /  ROBOT BRAIN")
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(signal)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var sourceControls: some View {
        HStack(spacing: 8) {
            Button { model.chooseDemo() } label: {
                Label("デモ", systemImage: "square.stack.3d.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InputButton(selected: !model.isCamera))
            .accessibilityAddTraits(!model.isCamera ? .isSelected : [])
            Button { Task { await model.chooseCamera() } } label: {
                Label("カメラ", systemImage: "camera")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InputButton(selected: model.isCamera))
            .disabled(!model.cameraAvailable)
            .opacity(model.cameraAvailable ? 1 : 0.45)
            .accessibilityAddTraits(model.isCamera ? .isSelected : [])
        }
    }

    private var sceneControls: some View {
        VStack(alignment: .leading, spacing: 4) {
            panelTitle("デモシナリオ")
            HStack(spacing: 5) {
                ForEach(DemoScene.allCases) { scene in
                    Button {
                        model.scene = scene
                        model.tick()
                    } label: {
                        Text(scene.title).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InputButton(selected: model.scene == scene))
                    .accessibilityIdentifier(scene.rawValue)
                    .accessibilityAddTraits(model.scene == scene ? .isSelected : [])
                }
            }
        }
    }

    private var decisionStrip: some View {
        HStack(alignment: .top, spacing: 8) {
            readout("反射状態", model.reflex.rawValue, id: "reflex", color: model.reflex.tint)
            readout("判断", model.decision.title, id: "decision", color: .white)
            readout("前方スコア", model.perception.map { String(Int($0.clearance.rounded())) } ?? "—",
                    id: "clearance", color: .white)
        }
    }

    private var framePanels: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                panelTitle("エッジ画像")
                ZStack {
                    ink
                    if let image = model.perception?.edgeImage {
                        Image(decorative: image, scale: 1)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Text("入力待ち").font(.caption).foregroundStyle(.secondary)
                    }
                    GeometryReader { proxy in
                        Rectangle()
                            .strokeBorder(signal.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .frame(width: proxy.size.height * 0.75, height: proxy.size.height * 0.2)
                            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    }
                    .accessibilityHidden(true)
                }
                .frame(height: 138)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 7) {
                panelTitle("仮想ロボット")
                RobotMap(robot: model.simulation, color: model.reflex.tint)
                    .frame(height: 138)
                    .accessibilityLabel("仮想ロボットの軌跡")
                    .accessibilityValue("\(model.simulation.trail.count) 点")
                    .accessibilityIdentifier("robotMap")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var steering: some View {
        VStack(alignment: .leading, spacing: 6) {
            panelTitle("ステアリング · 9分割エッジ密度")
            HStack(spacing: 5) {
                ForEach(0..<9) { index in
                    let value = model.perception?.columns[index] ?? 0
                    RoundedRectangle(cornerRadius: 3)
                        .fill(ink)
                        .overlay(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(value >= 0.65 ? Color.red : value >= 0.35 ? .yellow : signal)
                                .frame(height: model.perception == nil ? 0 : max(2, 31 * value))
                        }
                        .frame(height: 31)
                        .accessibilityLabel("列 \(index + 1)")
                        .accessibilityValue(model.perception == nil ? "入力なし" : "\(Int(value * 100))%")
                }
            }
            HStack {
                Text("左")
                Spacer()
                Text("中央")
                Spacer()
                Text("右")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func panelTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func readout(_ title: String, _ value: String, id: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .monospaced))
                .foregroundStyle(color)
                .accessibilityIdentifier(id)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct InputButton: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(selected ? ink : .white)
            .frame(minHeight: 44)
            .background(selected ? signal : panel, in: RoundedRectangle(cornerRadius: 9))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct RobotMap: View {
    let robot: RobotSimulation
    let color: Color

    var body: some View {
        Canvas { context, size in
            var grid = Path()
            for fraction in stride(from: 0.1, to: 1.0, by: 0.1) {
                grid.move(to: .init(x: size.width * fraction, y: 0))
                grid.addLine(to: .init(x: size.width * fraction, y: size.height))
                grid.move(to: .init(x: 0, y: size.height * fraction))
                grid.addLine(to: .init(x: size.width, y: size.height * fraction))
            }
            context.stroke(grid, with: .color(panel), lineWidth: 1)

            func point(_ p: CGPoint) -> CGPoint {
                CGPoint(x: p.x * size.width, y: p.y * size.height)
            }
            let center = point(robot.position)
            if let first = robot.trail.first {
                var trail = Path()
                trail.move(to: point(first))
                for p in robot.trail.dropFirst() { trail.addLine(to: point(p)) }
                trail.addLine(to: center)
                context.stroke(trail, with: .color(signal.opacity(0.55)), lineWidth: 2)
            }
            let ring = CGRect(x: center.x - 12, y: center.y - 12, width: 24, height: 24)
            context.fill(Path(ellipseIn: ring), with: .color(color.opacity(0.18)))
            context.stroke(Path(ellipseIn: ring), with: .color(color.opacity(0.7)), lineWidth: 1)

            func vertex(_ angle: Double, _ radius: Double) -> CGPoint {
                CGPoint(
                    x: center.x + sin(robot.heading + angle) * radius,
                    y: center.y - cos(robot.heading + angle) * radius
                )
            }
            var arrow = Path()
            arrow.move(to: vertex(0, 9))
            arrow.addLine(to: vertex(2.4, 8))
            arrow.addLine(to: center)
            arrow.addLine(to: vertex(-2.4, 8))
            arrow.closeSubpath()
            context.fill(arrow, with: .color(color))
        }
        .background(ink, in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private extension DemoScene {
    var title: String {
        switch self {
        case .clear: return "開けた道"
        case .obstacleLeft: return "左に障害"
        case .obstacleRight: return "右に障害"
        case .blocked: return "通行止め"
        }
    }
}

private extension Reflex {
    var tint: Color {
        switch self {
        case .normal: return signal
        case .caution: return .yellow
        case .halt: return .red
        }
    }
}

private extension Decision {
    var title: String {
        switch self {
        case .forward: return "前進"
        case .left: return "左旋回"
        case .right: return "右旋回"
        case .stop: return "停止"
        }
    }
}
