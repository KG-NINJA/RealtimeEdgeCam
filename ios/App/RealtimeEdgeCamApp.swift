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
    @Environment(\.dynamicTypeSize) private var typeSize
    private let clock = Timer.publish(every: 0.17, on: .main, in: .common).autoconnect()
    private let scoreHelp = "エッジ（輪郭）が少ないほど高い値。距離や安全性を示すものではありません。"

    private var expandedLayout: Bool { typeSize >= .xxxLarge }
    private var visualHeight: CGFloat { expandedLayout ? 200 : 138 }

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
                if !expandedLayout { frameGuide }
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
                Text("RealtimeEdgeCam")
                    .font(.title2.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                Text("A-1  /  ROBOT BRAIN")
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .tracking(typeSize.isAccessibilitySize ? 0 : 2)
                    .foregroundStyle(signal)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var sourceControls: some View {
        adaptiveRow(stacked: typeSize.isAccessibilitySize, spacing: 8) {
            Button { model.chooseDemo() } label: {
                Label("デモ", systemImage: "square.stack.3d.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(InputButton(selected: !model.isCamera))
            .accessibilityIdentifier("demoSource")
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
        let columnCount = typeSize.isAccessibilitySize ? 1 : expandedLayout ? 2 : 4
        let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: columnCount)
        return VStack(alignment: .leading, spacing: 4) {
            panelTitle("デモシナリオ")
            LazyVGrid(columns: columns, spacing: 5) {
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
        let score = model.perception.map { Int($0.clearance.rounded()) }
        return adaptiveRow(stacked: expandedLayout, spacing: 8) {
            readout("反射状態", model.reflex.title, id: "reflex", color: model.reflex.tint,
                    spokenValue: "\(model.reflex.title) (\(model.reflex.rawValue))", stateCode: model.reflex.rawValue)
            readout("判断", model.decision.title, id: "decision", color: .white,
                    spokenValue: "\(model.decision.title)。\(model.decisionReason.rawValue)")
            readout("前方の輪郭スコア", score.map { "\($0) / 100" } ?? "—", id: "clearance", color: .white,
                    spokenValue: (score.map { "100点中\($0)点。" } ?? "入力なし。") + scoreHelp)
        }
    }

    private var decisionGuide: some View {
        VStack(alignment: .leading, spacing: 4) {
            panelTitle("判断の理由")
            Text(model.decisionReason.rawValue)
                .font(.caption)
                .accessibilityIdentifier("decisionReason")
            Text(scoreHelp)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("scoreGuide")
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private var framePanels: some View {
        adaptiveRow(stacked: expandedLayout, spacing: 8) {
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
                .frame(height: visualHeight)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                if expandedLayout { frameGuide }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 7) {
                frameHeading("仮想ロボット", "直進時は上向きに復帰", identifier: "mapMode")
                RobotMap(robot: model.simulation, color: model.reflex.tint)
                    .frame(height: visualHeight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("仮想ロボットの位置と向き")
                    .accessibilityValue(robotSummary)
                    .accessibilityIdentifier("robotMap")
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var frameGuide: some View {
        Text("破線：輪郭密度を測る範囲。前方の判定には中央3列を使用します。")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("frameGuide")
    }

    private var robotSummary: String {
        let robot = model.simulation
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))
        let x = Double(robot.position.x).formatted(format)
        let y = Double(robot.position.y).formatted(format)
        let angle = Int((robot.heading * 180 / .pi).rounded())
        let heading = angle == 0 ? "上向き" : "上から\(angle < 0 ? "左" : "右")に\(abs(angle))度"
        return "仮想座標 X \(x)、Y \(y)。向きは\(heading)。軌跡 \(robot.trail.count) 点。"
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

    private let mediumDensityThreshold = 0.35
    private let highDensityThreshold = 0.65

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
                                .fill(value >= highDensityThreshold ? Color.red :
                                      value >= mediumDensityThreshold ? .yellow : signal)
                                .frame(height: model.perception == nil ? 0 : max(2, 31 * value))
                        }
                        .frame(height: 31)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ステアリング、9分割の輪郭密度")
        .accessibilityValue(steeringSummary)
        .accessibilityIdentifier("steeringSummary")
    }

    private var steeringSummary: String {
        guard let columns = model.perception?.columns else { return "入力なし" }
        let averages = [("左", 0..<3), ("中央", 3..<6), ("右", 6..<9)].map { area, range in
            let density = columns[range].reduce(0, +) / Double(range.count)
            return "\(area) \(Int((density * 100).rounded())) パーセント"
        }.joined(separator: "、")
        let details = columns.enumerated().map { index, density in
            let level = density >= highDensityThreshold ? "（高密度）" :
                density >= mediumDensityThreshold ? "（中密度）" : ""
            return "列\(index + 1) \(Int((density * 100).rounded())) パーセント\(level)"
        }.joined(separator: "、")
        return "\(averages)。左から、\(details)"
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
                .accessibilityIdentifier("reflexHistory")
            if model.reflexEvents.isEmpty {
                Text("反射状態が変わると、ここに表示されます。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(model.reflexEvents.reversed()) { event in
                let time = eventTimeFormatter.string(from: event.timestamp)
                let state = "\(event.reflex.title) (\(event.reflex.rawValue))"
                adaptiveRow(stacked: expandedLayout, spacing: expandedLayout ? 3 : 9) {
                    Text(time)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state)
                            .font(.system(.caption, design: .monospaced).bold())
                            .foregroundStyle(event.reflex.tint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(event.reason.label).font(.caption)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(time)、\(state)")
                .accessibilityValue(event.reason.label)
                .accessibilityIdentifier("reflexEvent-\(event.reflex.rawValue)")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
    }

    private func adaptiveRow<Content: View>(stacked: Bool, spacing: CGFloat,
                                             @ViewBuilder content: () -> Content) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        return layout { content() }
    }

    private func readout(_ title: String, _ value: String, id: String, color: Color, spokenValue: String,
                         stateCode: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let stateCode {
                Text(stateCode)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 75, alignment: .topLeading)
        .background(panel, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue)
        .accessibilityIdentifier(id)
    }
}

private struct InputButton: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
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
