import SwiftUI
import UIKit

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
private let eventTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter
}()

struct DashboardView: View {
    @StateObject private var model = DashboardModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    private let clock = Timer.publish(every: 0.17, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                sourceControls
                cameraStatus
                if !model.isCamera { sceneControls }
                decisionStrip
                decisionGuide
                framePanels
                Text("破線：輪郭密度を測る範囲。前方の判定には中央3列を使用します。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("frameGuide")
                steering
                recentEvents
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
            .disabled(model.cameraUnavailableReason != nil)
            .opacity(model.cameraUnavailableReason == nil ? 1 : 0.45)
            .accessibilityIdentifier("cameraSource")
            .accessibilityAddTraits(model.isCamera ? .isSelected : [])
        }
    }

    @ViewBuilder
    private var cameraStatus: some View {
        if let reason = model.cameraUnavailableReason {
            Label(reason, systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("cameraUnavailable")
        } else if let issue = model.cameraIssue {
            VStack(alignment: .leading, spacing: 4) {
                Label(issue.message, systemImage: "exclamationmark.triangle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.yellow)
                    .accessibilityIdentifier("cameraIssue")
                Text("デモ映像（合成）で動作中")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if issue.needsSettings {
                    Button("設定を開く") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .accessibilityIdentifier("cameraSettings")
                    .frame(minHeight: 44, alignment: .leading)
                } else {
                    Button("カメラを再試行") { Task { await model.chooseCamera() } }
                        .accessibilityIdentifier("cameraRetry")
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
            .tint(signal)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))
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
            readout("反射状態", model.reflex.title, id: "reflexJapanese", color: model.reflex.tint,
                    stateCode: model.reflex.rawValue)
            readout("判断", model.decision.title, id: "decision", color: .white)
            readout("前方の輪郭スコア", model.perception.map { "\(Int($0.clearance.rounded())) / 100" } ?? "—",
                    id: "clearance", color: .white)
        }
    }

    private var decisionGuide: some View {
        VStack(alignment: .leading, spacing: 4) {
            panelTitle("判断の理由")
            Text(model.decisionReason.rawValue)
                .font(.caption)
                .accessibilityIdentifier("decisionReason")
            Text("エッジ（輪郭）が少ないほど高い値。距離や安全性を示すものではありません。")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("scoreGuide")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private var framePanels: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                frameHeading("エッジ画像", model.isCamera ? "入力: カメラ" : "入力: デモ映像（合成）",
                             identifier: "frameSource")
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
                        let width = min(proxy.size.width, proxy.size.height * 0.75)
                        Rectangle()
                            .strokeBorder(signal.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .frame(width: width, height: width / 0.75 * 0.2)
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
                frameHeading("仮想ロボット", "直進時は上向きに復帰", identifier: "mapMode")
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

    private func frameHeading(_ title: String, _ detail: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            panelTitle(title)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(signal)
                .accessibilityIdentifier(identifier)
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

    private var recentEvents: some View {
        VStack(alignment: .leading, spacing: 8) {
            panelTitle("直近の反射イベント")
            if model.reflexEvents.isEmpty {
                Text("反射状態が変わると、ここに表示されます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.reflexEvents.reversed()) { event in
                HStack(alignment: .top, spacing: 9) {
                    Text(eventTimeFormatter.string(from: event.timestamp))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(event.reflex.title) (\(event.reflex.rawValue))")
                            .font(.system(.caption, design: .monospaced).bold())
                            .foregroundStyle(event.reflex.tint)
                        Text(event.reason.label).font(.caption)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reflexEvent-\(event.reflex.rawValue)")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func readout(_ title: String, _ value: String, id: String, color: Color,
                         stateCode: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier(id)
            if let stateCode {
                Text(stateCode)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(color)
                    .accessibilityIdentifier("reflex")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 75, alignment: .topLeading)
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
            let viewport = RobotViewport(size: size, position: robot.position)
            guard viewport.scale > 0 else { return }
            let gridStep = viewport.scale * 0.1
            let origin = viewport.point(.zero)
            func firstGridLine(_ offset: Double) -> Double {
                let offset = offset.truncatingRemainder(dividingBy: gridStep)
                return offset < 0 ? offset + gridStep : offset
            }
            var grid = Path()
            for x in stride(from: firstGridLine(origin.x), through: size.width, by: gridStep) {
                grid.move(to: .init(x: x, y: 0))
                grid.addLine(to: .init(x: x, y: size.height))
            }
            for y in stride(from: firstGridLine(origin.y), through: size.height, by: gridStep) {
                grid.move(to: .init(x: 0, y: y))
                grid.addLine(to: .init(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(panel), lineWidth: 1)

            let center = viewport.point(robot.position)
            if let first = robot.trail.first {
                var trail = Path()
                trail.move(to: viewport.point(first))
                for p in robot.trail.dropFirst() { trail.addLine(to: viewport.point(p)) }
                trail.addLine(to: center)
                context.stroke(trail, with: .color(signal.opacity(0.55)), lineWidth: 2)
            }
            let ring = CGRect(x: center.x - 12, y: center.y - 12, width: 24, height: 24)
            context.fill(Path(ellipseIn: ring), with: .color(color.opacity(0.18)))
            context.stroke(Path(ellipseIn: ring), with: .color(color.opacity(0.7)), lineWidth: 1)

            func vertex(_ angle: Double, _ radius: Double) -> CGPoint {
                let vector = viewport.headingVector(robot.heading + angle, length: radius / viewport.scale)
                return CGPoint(x: center.x + vector.dx, y: center.y + vector.dy)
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

private extension ReflexEvent.Reason {
    var label: String {
        switch self {
        case let .belowThreshold(score, threshold):
            return "前方スコア \(format(score))：閾値 \(format(threshold)) 未満"
        case let .aboveThreshold(score, threshold):
            return "前方スコア \(format(score))：復帰閾値 \(format(threshold)) を超過"
        case let .clearedStop(score, threshold):
            return "前方スコア \(format(score))：停止閾値 \(format(threshold)) 以上、注意して再開"
        case .noInput: return "カメラ入力が途切れました"
        case .inputChanged: return "入力の切り替え中"
        case .paused: return "アプリが非アクティブになりました"
        }
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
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
    var title: String {
        switch self {
        case .normal: return "通常"
        case .caution: return "注意"
        case .halt: return "停止"
        }
    }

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
