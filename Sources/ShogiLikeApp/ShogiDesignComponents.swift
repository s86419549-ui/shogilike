import SwiftUI
#if canImport(ShogiLikeEngine)
import ShogiLikeEngine
#endif

// MARK: - 縁取りテキスト

/// 動画準拠の太い縁取り付きテキスト（軽量オフセット描画・iOS 16互換）。
struct OutlinedText: View {
    let text: String
    let font: Font
    let textColor: Color
    let strokeColor: Color
    var lineWidth: CGFloat = 1.6

    var body: some View {
        ZStack {
            Text(text).offset(x: -lineWidth, y: 0).foregroundColor(strokeColor)
            Text(text).offset(x: lineWidth, y: 0).foregroundColor(strokeColor)
            Text(text).offset(x: 0, y: -lineWidth).foregroundColor(strokeColor)
            Text(text).offset(x: 0, y: lineWidth).foregroundColor(strokeColor)
            Text(text).offset(x: -lineWidth * 0.7, y: -lineWidth * 0.7).foregroundColor(strokeColor)
            Text(text).offset(x: lineWidth * 0.7, y: -lineWidth * 0.7).foregroundColor(strokeColor)
            Text(text).offset(x: -lineWidth * 0.7, y: lineWidth * 0.7).foregroundColor(strokeColor)
            Text(text).offset(x: lineWidth * 0.7, y: lineWidth * 0.7).foregroundColor(strokeColor)
            Text(text).foregroundColor(textColor)
        }
        .font(font)
    }
}

// MARK: - 五角形将棋駒シェイプ

/// 本家『将棋ライク』と同じ五角形の将棋駒形状。
struct ShogiPieceShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: 0))
        path.addLine(to: CGPoint(x: w * 0.87, y: h * 0.16))
        path.addLine(to: CGPoint(x: w * 0.98, y: h * 0.98))
        path.addLine(to: CGPoint(x: w * 0.02, y: h * 0.98))
        path.addLine(to: CGPoint(x: w * 0.13, y: h * 0.16))
        path.closeSubpath()
        return path
    }
}

// MARK: - レアリティ配色ヘルパー

enum ShogiRarityStyle {
    static func gradient(for rarity: PieceRarity, specialColor: String? = nil) -> LinearGradient {
        switch rarity {
        case .common:
            return LinearGradient(
                colors: [
                    Color(red: 0.99, green: 0.74, blue: 0.44),
                    Color(red: 0.97, green: 0.61, blue: 0.31)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .silver:
            return LinearGradient(
                colors: [
                    Color(red: 0.89, green: 0.92, blue: 0.96),
                    Color(red: 0.66, green: 0.72, blue: 0.79)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .gold:
            return LinearGradient(
                colors: [
                    Color(red: 1.00, green: 0.93, blue: 0.34),
                    Color(red: 0.91, green: 0.68, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .secret:
            return LinearGradient(
                colors: [
                    Color(red: 1.00, green: 0.56, blue: 0.72),
                    Color(red: 1.00, green: 0.93, blue: 0.42),
                    Color(red: 0.52, green: 0.94, blue: 0.76),
                    Color(red: 0.54, green: 0.72, blue: 1.00),
                    Color(red: 0.85, green: 0.54, blue: 1.00)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .specialColor:
            switch specialColor {
            case "crimson":
                return LinearGradient(colors: [Color(red: 0.86, green: 0.14, blue: 0.18), Color(red: 0.48, green: 0.04, blue: 0.08)], startPoint: .top, endPoint: .bottom)
            case "black":
                return LinearGradient(colors: [Color(red: 0.30, green: 0.28, blue: 0.34), Color(red: 0.10, green: 0.09, blue: 0.12)], startPoint: .top, endPoint: .bottom)
            case "white":
                return LinearGradient(colors: [Color.white, Color(red: 0.88, green: 0.90, blue: 0.94)], startPoint: .top, endPoint: .bottom)
            case "navy":
                return LinearGradient(colors: [Color(red: 0.22, green: 0.32, blue: 0.68), Color(red: 0.09, green: 0.13, blue: 0.34)], startPoint: .top, endPoint: .bottom)
            case "brown":
                return LinearGradient(colors: [Color(red: 0.62, green: 0.40, blue: 0.24), Color(red: 0.38, green: 0.22, blue: 0.12)], startPoint: .top, endPoint: .bottom)
            case "orange":
                return LinearGradient(colors: [Color(red: 1.0, green: 0.64, blue: 0.22), Color(red: 0.88, green: 0.38, blue: 0.08)], startPoint: .top, endPoint: .bottom)
            case "red_white":
                return LinearGradient(colors: [Color(red: 0.92, green: 0.26, blue: 0.26), Color.white], startPoint: .top, endPoint: .bottom)
            default:
                return LinearGradient(colors: [Color(red: 0.72, green: 0.45, blue: 0.88), Color(red: 0.42, green: 0.18, blue: 0.62)], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    static func usesLightInk(for rarity: PieceRarity, specialColor: String? = nil) -> Bool {
        guard rarity == .specialColor else { return false }
        return specialColor == "crimson" || specialColor == "black" || specialColor == "navy" || specialColor == "brown"
    }
}

// MARK: - 縦書き駒名

private struct VerticalPieceNameView: View {
    let name: String
    let fontSize: CGFloat
    let color: Color

    var body: some View {
        let chars = Array(name)
        VStack(spacing: chars.count >= 3 ? -fontSize * 0.16 : -fontSize * 0.08) {
            ForEach(0..<chars.count, id: \.self) { idx in
                Text(String(chars[idx]))
                    .font(.system(size: fontSize, weight: .black, design: .serif))
                    .foregroundColor(color)
                    .minimumScaleFactor(0.4)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - 五角形将棋駒ビュー（盤面・ドラフト・詳細アイコン共通）

/// 動画準拠の五角形将棋駒ビュー。
/// - 敵軍は180°回転（下向き）
/// - 四隅数値（左上＝攻赤・右上＝防青・右下＝体緑、すべて白縁取り、0は非表示）
struct ShogiPieceView: View {
    let name: String
    let rarity: PieceRarity
    let specialColor: String?
    let side: Side
    let isPromoted: Bool
    let atkText: String?
    let defText: String?
    let hpText: String?
    var showsStats: Bool = true
    var isSelected: Bool = false

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let isEnemy = (side == .enemy)
            let charCount = max(1, name.count)
            let baseCharFont = charCount == 1
                ? size * 0.43
                : (charCount == 2 ? size * 0.31 : max(7.5, size * 0.23))
            let statFont = max(7.5, size * 0.23)
            let statStroke = max(0.55, size * 0.024)
            let inkColor: Color = isPromoted
                ? .red
                : (ShogiRarityStyle.usesLightInk(for: rarity, specialColor: specialColor) ? .white : .black)

            ZStack {
                ShogiPieceShape()
                    .fill(ShogiRarityStyle.gradient(for: rarity, specialColor: specialColor))
                    .overlay(
                        ShogiPieceShape()
                            .stroke(
                                isSelected ? Color.yellow : Color.black.opacity(0.28),
                                lineWidth: isSelected ? 2.4 : 0.8
                            )
                    )
                    .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
                    .rotationEffect(.degrees(isEnemy ? 180 : 0))

                VerticalPieceNameView(name: name, fontSize: baseCharFont, color: inkColor)
                    .offset(y: isEnemy ? -size * 0.065 : size * 0.065)
                    .rotationEffect(.degrees(isEnemy ? 180 : 0))

                if showsStats {
                    // 動画準拠: 自軍は 左上=攻(赤) 右上=防(青) 右下=体(緑)
                    // 敵軍は 180°回転位置（右下=攻(赤) 左下=防(青) 左上=体(緑)）で視認性を保つ
                    statCornerOverlay(
                        atk: atkText,
                        def: defText,
                        hp: hpText,
                        fontSize: statFont,
                        strokeWidth: statStroke,
                        isEnemy: isEnemy
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    @ViewBuilder
    private func statCornerOverlay(atk: String?, def: String?, hp: String?, fontSize: CGFloat, strokeWidth: CGFloat, isEnemy: Bool) -> some View {
        let font = Font.system(size: fontSize, weight: .black, design: .rounded)
        if !isEnemy {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if let atk {
                        OutlinedText(text: atk, font: font, textColor: Color(red: 0.88, green: 0.12, blue: 0.12), strokeColor: .white, lineWidth: strokeWidth)
                    }
                    Spacer(minLength: 0)
                    if let def {
                        OutlinedText(text: def, font: font, textColor: Color(red: 0.10, green: 0.36, blue: 0.90), strokeColor: .white, lineWidth: strokeWidth)
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    if let hp {
                        OutlinedText(text: hp, font: font, textColor: Color(red: 0.08, green: 0.62, blue: 0.18), strokeColor: .white, lineWidth: strokeWidth)
                    }
                }
            }
            .padding(.horizontal, 1.5)
            .padding(.vertical, 1)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if let hp {
                        OutlinedText(text: hp, font: font, textColor: Color(red: 0.08, green: 0.62, blue: 0.18), strokeColor: .white, lineWidth: strokeWidth)
                    }
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    if let def {
                        OutlinedText(text: def, font: font, textColor: Color(red: 0.10, green: 0.36, blue: 0.90), strokeColor: .white, lineWidth: strokeWidth)
                    }
                    Spacer(minLength: 0)
                    if let atk {
                        OutlinedText(text: atk, font: font, textColor: Color(red: 0.88, green: 0.12, blue: 0.12), strokeColor: .white, lineWidth: strokeWidth)
                    }
                }
            }
            .padding(.horizontal, 1.5)
            .padding(.vertical, 1)
        }
    }
}

extension ShogiPieceView {
    /// 盤面駒インスタンスから生成（0の攻/防は自動非表示）。
    static func from(
        instance: PieceInstance,
        notation: InfinityNotation,
        isSelected: Bool = false
    ) -> ShogiPieceView {
        let def = instance.definition
        let atkDisplay: String? = (!instance.atkIsInfinity && instance.atk == 0) ? nil : instance.displayATK
        let defDisplay: String? = (!instance.defIsInfinity && instance.def == 0) ? nil : instance.displayDEF
        let hpDisplay: String? = instance.displayHP(notation: notation)
        return ShogiPieceView(
            name: def.displayName,
            rarity: def.rarity,
            specialColor: def.specialColor,
            side: instance.side,
            isPromoted: instance.isPromotedRedText,
            atkText: atkDisplay,
            defText: defDisplay,
            hpText: hpDisplay,
            showsStats: true,
            isSelected: isSelected
        )
    }

    /// ドラフトカード・詳細アイコン用（数値非表示オプション付き）。
    static func from(
        definition: PieceDefinition,
        isPromoted: Bool = false,
        showsStats: Bool = false,
        notation: InfinityNotation = .infinity,
        isSelected: Bool = false
    ) -> ShogiPieceView {
        let atkDisplay: String? = (!definition.atkIsInfinity && definition.atk == 0) ? nil : definition.displayATK
        let defDisplay: String? = (!definition.defIsInfinity && definition.def == 0) ? nil : definition.displayDEF
        return ShogiPieceView(
            name: definition.displayName,
            rarity: definition.rarity,
            specialColor: definition.specialColor,
            side: .player,
            isPromoted: isPromoted || definition.acquisition == .promoted,
            atkText: atkDisplay,
            defText: defDisplay,
            hpText: definition.displayHP(notation: notation),
            showsStats: showsStats,
            isSelected: isSelected
        )
    }
}

// MARK: - 5×5 移動範囲グリッド

/// 動画準拠の 5×5 移動範囲グリッド（中央オレンジ五角形・通常＝黄・直線＝紫・効果＝水色）。
struct MoveRangeGridView: View {
    let definition: PieceDefinition
    var cellSize: CGFloat = 14
    var isEnemy: Bool = false

    var body: some View {
        let stepSet = Set(definition.moves.map { isEnemy ? GridOffset(-$0.dx, -$0.dy) : $0 })
        let effectSet = Set(definition.effectRange.map { isEnemy ? GridOffset(-$0.dx, -$0.dy) : $0 })
        let slideSet = computeSlideCells()

        VStack(spacing: 1) {
            ForEach(-2...2, id: \.self) { dy in
                HStack(spacing: 1) {
                    ForEach(-2...2, id: \.self) { dx in
                        let off = GridOffset(dx, dy)
                        let isCenter = (dx == 0 && dy == 0)
                        ZStack {
                            Rectangle()
                                .fill(cellColor(off: off, isCenter: isCenter, stepSet: stepSet, slideSet: slideSet, effectSet: effectSet))
                                .overlay(
                                    Rectangle()
                                        .stroke(Color.white.opacity(0.65), lineWidth: 0.7)
                                )
                            if isCenter {
                                ShogiPieceShape()
                                    .fill(Color(red: 0.98, green: 0.65, blue: 0.28))
                                    .overlay(ShogiPieceShape().stroke(Color.white.opacity(0.8), lineWidth: 0.5))
                                    .padding(1.5)
                                    .rotationEffect(.degrees(isEnemy ? 180 : 0))
                            }
                        }
                        .frame(width: cellSize, height: cellSize)
                    }
                }
            }
        }
        .background(Color.black.opacity(0.45))
        .overlay(Rectangle().stroke(Color.white.opacity(0.75), lineWidth: 1))
    }

    private func computeSlideCells() -> Set<GridOffset> {
        var result: Set<GridOffset> = []
        for dir in definition.slideDirections {
            let ddx = isEnemy ? -dir.dx : dir.dx
            let ddy = isEnemy ? -dir.dy : dir.dy
            for k in 1...2 {
                let x = ddx * k
                let y = ddy * k
                if abs(x) <= 2 && abs(y) <= 2 {
                    result.insert(GridOffset(x, y))
                }
            }
        }
        return result
    }

    private func cellColor(
        off: GridOffset,
        isCenter: Bool,
        stepSet: Set<GridOffset>,
        slideSet: Set<GridOffset>,
        effectSet: Set<GridOffset>
    ) -> Color {
        if isCenter { return Color(red: 0.34, green: 0.22, blue: 0.28) }
        if definition.canMoveAnywhere { return Color(red: 0.78, green: 0.56, blue: 0.94).opacity(0.75) }
        if effectSet.contains(off) { return Color(red: 0.30, green: 0.85, blue: 0.95).opacity(0.85) }
        if slideSet.contains(off) { return Color(red: 0.86, green: 0.62, blue: 0.92).opacity(0.90) }
        if stepSet.contains(off) { return Color(red: 0.98, green: 0.84, blue: 0.32).opacity(0.95) }
        return Color(red: 0.34, green: 0.25, blue: 0.31).opacity(0.85)
    }
}

// MARK: - 駒詳細パネル（BattleView / DraftView 共通）

/// 暗い半透明角丸ボックス＋細い白枠の詳細パネル。
/// 白背景に白文字の視認性バグを根本解消する。
struct PieceDetailPanelView: View {
    let definition: PieceDefinition
    let atkDisplay: String
    let defDisplay: String
    let hpDisplay: String
    let isPromoted: Bool
    let isPreviewingPromotion: Bool
    let resistanceBadges: [String]
    let hasPromotionChain: Bool
    let onCyclePromotion: () -> Void
    var panelHeight: CGFloat = 118
    var isEnemy: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            // 左: 五角形アイコン + 攻撃 / 防御 / 体力
            VStack(spacing: 4) {
                ShogiPieceView.from(
                    definition: definition,
                    isPromoted: isPromoted,
                    showsStats: false
                )
                .frame(width: 44, height: 48)

                VStack(alignment: .leading, spacing: 1) {
                    statRow(label: "攻撃", value: atkDisplay, color: Color(red: 1.0, green: 0.56, blue: 0.56))
                    statRow(label: "防御", value: defDisplay, color: Color(red: 0.58, green: 0.78, blue: 1.0))
                    statRow(label: "体力", value: hpDisplay, color: Color(red: 0.56, green: 0.96, blue: 0.62))
                }
            }
            .frame(width: 76)

            // 中央: 5×5 移動範囲グリッド
            VStack(spacing: 2) {
                MoveRangeGridView(definition: definition, cellSize: 13.5, isEnemy: isEnemy)
                if isEnemy {
                    Text("敵方向基準")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                }
            }

            // 右: スクロール可能な説明文
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(definition.displayName)
                            .font(.caption.bold())
                            .foregroundColor(isPromoted ? Color(red: 1.0, green: 0.45, blue: 0.45) : .white)
                        if isPreviewingPromotion {
                            Text("成り")
                                .font(.system(size: 8, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.purple.opacity(0.65), in: Capsule())
                                .foregroundColor(.white)
                        }
                        if definition.source == .fanmade {
                            Text("妄想")
                                .font(.system(size: 8, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Color.pink.opacity(0.65), in: Capsule())
                                .foregroundColor(.white)
                        }
                    }

                    if !resistanceBadges.isEmpty {
                        Text(resistanceBadges.joined(separator: " / "))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0))
                    }

                    Text(definition.abilityText.isEmpty ? "通常の移動駒。" : definition.abilityText)
                        .font(.system(size: 10.5))
                        .foregroundColor(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 2)
            }
            .frame(maxHeight: panelHeight - 16)

            // 右端: 縦書き「成りを見る」ボタン（多段成り巡回）
            if hasPromotionChain {
                Button(action: onCyclePromotion) {
                    VStack(spacing: 1) {
                        Text("▼")
                            .font(.system(size: 8, weight: .bold))
                        let labelChars = Array("成りを見る")
                        ForEach(0..<labelChars.count, id: \.self) { idx in
                            Text(String(labelChars[idx]))
                                .font(.system(size: 10, weight: .bold))
                        }
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 5)
                    .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.65), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(height: panelHeight)
        .background(Color.black.opacity(0.80), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.85), lineWidth: 1.5))
    }

    private func statRow(label: String, value: String, color: Color) -> some View {
        HStack(spacing: 2) {
            Text("\(label):")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(.white.opacity(0.85))
            Spacer(minLength: 0)
            Text(value)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - 動画準拠 オレンジ将棋駒ツマミのスライダー

struct OrangeShogiSlider: View {
    let label: String
    @Binding var value: Double
    var trackWidth: CGFloat = 78

    var body: some View {
        HStack(spacing: 6) {
            OutlinedText(
                text: label,
                font: .system(size: 11, weight: .black),
                textColor: .white,
                strokeColor: .black,
                lineWidth: 1.2
            )
            .frame(width: 30, alignment: .leading)

            GeometryReader { geo in
                let w = geo.size.width
                let clamped = min(max(value, 0), 1)
                let thumbX = w * CGFloat(clamped)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.92))
                        .frame(height: 5)
                        .overlay(Capsule().stroke(Color.black.opacity(0.35), lineWidth: 0.7))

                    ShogiPieceShape()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 1.0, green: 0.72, blue: 0.34), Color(red: 0.92, green: 0.45, blue: 0.14)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(ShogiPieceShape().stroke(Color.black.opacity(0.45), lineWidth: 0.6))
                        .frame(width: 14, height: 17)
                        .position(x: min(max(thumbX, 7), w - 7), y: geo.size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            value = Double(min(max(gesture.location.x / max(w, 1), 0), 1))
                        }
                )
            }
            .frame(width: trackWidth, height: 20)
        }
    }
}

// MARK: - ステージ別 和風背景（グラデーション＋桜花びら・和花シルエット）

struct JapaneseFloralBackgroundView: View {
    let theme: BackgroundTheme
    var level: Int? = nil

    var body: some View {
        ZStack {
            gradient(for: theme, level: level)
            Canvas { context, size in
                let flowerColor = petalColor(for: theme)
                drawStylizedFlower(in: &context, center: CGPoint(x: size.width * 0.18, y: size.height * 0.78), radius: size.width * 0.28, rotation: -0.3, color: flowerColor)
                drawStylizedFlower(in: &context, center: CGPoint(x: size.width * 0.86, y: size.height * 0.16), radius: size.width * 0.22, rotation: 0.5, color: flowerColor)
                drawStylizedFlower(in: &context, center: CGPoint(x: size.width * 0.88, y: size.height * 0.86), radius: size.width * 0.16, rotation: 1.1, color: flowerColor.opacity(0.65))
                drawStylizedFlower(in: &context, center: CGPoint(x: size.width * 0.10, y: size.height * 0.14), radius: size.width * 0.12, rotation: 0.2, color: flowerColor.opacity(0.55))
            }
        }
        .ignoresSafeArea()
    }

    private func gradient(for theme: BackgroundTheme, level: Int?) -> LinearGradient {
        if let level {
            switch level {
            case 1:
                return LinearGradient(colors: [Color(red: 1.00, green: 0.85, blue: 0.92), Color(red: 0.98, green: 0.72, blue: 0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 2:
                return LinearGradient(colors: [Color(red: 1.00, green: 0.88, blue: 0.88), Color(red: 0.98, green: 0.70, blue: 0.80)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 3:
                return LinearGradient(colors: [Color(red: 0.96, green: 0.78, blue: 0.93), Color(red: 0.92, green: 0.62, blue: 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 4:
                return LinearGradient(colors: [Color(red: 0.98, green: 0.68, blue: 0.82), Color(red: 0.90, green: 0.48, blue: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 5:
                return LinearGradient(colors: [Color(red: 0.86, green: 0.56, blue: 0.88), Color(red: 0.72, green: 0.36, blue: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 6:
                return LinearGradient(colors: [Color(red: 0.84, green: 0.64, blue: 0.95), Color(red: 0.68, green: 0.44, blue: 0.86)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 7:
                return LinearGradient(colors: [Color(red: 0.72, green: 0.68, blue: 0.98), Color(red: 0.54, green: 0.50, blue: 0.90)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 8:
                return LinearGradient(colors: [Color(red: 0.58, green: 0.62, blue: 0.98), Color(red: 0.40, green: 0.42, blue: 0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 9:
                return LinearGradient(colors: [Color(red: 0.54, green: 0.68, blue: 1.00), Color(red: 0.36, green: 0.48, blue: 0.92)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 10:
                return LinearGradient(colors: [Color(red: 0.40, green: 0.48, blue: 0.90), Color(red: 0.24, green: 0.30, blue: 0.74)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 11:
                return LinearGradient(colors: [Color(red: 0.44, green: 0.40, blue: 0.86), Color(red: 0.24, green: 0.22, blue: 0.64)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 12:
                return LinearGradient(colors: [Color(red: 0.28, green: 0.42, blue: 0.88), Color(red: 0.14, green: 0.24, blue: 0.66)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 13:
                return LinearGradient(colors: [Color(red: 0.22, green: 0.28, blue: 0.68), Color(red: 0.10, green: 0.14, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 14:
                return LinearGradient(colors: [Color(red: 0.88, green: 0.24, blue: 0.34), Color(red: 0.54, green: 0.08, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 15:
                return LinearGradient(colors: [Color(red: 0.95, green: 0.97, blue: 1.00), Color(red: 0.82, green: 0.87, blue: 0.95)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 16:
                return LinearGradient(colors: [Color(red: 0.84, green: 0.18, blue: 0.30), Color(red: 0.44, green: 0.06, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
            case 17:
                return LinearGradient(colors: [Color(red: 0.98, green: 0.99, blue: 1.00), Color(red: 0.88, green: 0.92, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing)
            default:
                break
            }
        }
        switch theme {
        case .pinkMagenta:
            return LinearGradient(
                colors: [Color(red: 0.99, green: 0.80, blue: 0.90), Color(red: 0.97, green: 0.62, blue: 0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .purpleLavender:
            return LinearGradient(
                colors: [Color(red: 0.82, green: 0.72, blue: 0.97), Color(red: 0.66, green: 0.48, blue: 0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .blueViolet:
            return LinearGradient(
                colors: [Color(red: 0.52, green: 0.68, blue: 1.00), Color(red: 0.34, green: 0.45, blue: 0.94)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .deepIndigo:
            return LinearGradient(
                colors: [Color(red: 0.36, green: 0.38, blue: 0.78), Color(red: 0.18, green: 0.20, blue: 0.52)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .crimsonSakura:
            return LinearGradient(
                colors: [Color(red: 0.88, green: 0.24, blue: 0.34), Color(red: 0.54, green: 0.08, blue: 0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .endgameWhiteSakura:
            return LinearGradient(
                colors: [Color(red: 0.97, green: 0.98, blue: 1.00), Color(red: 0.86, green: 0.91, blue: 0.98)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func petalColor(for theme: BackgroundTheme) -> Color {
        switch theme {
        case .endgameWhiteSakura:
            return Color(red: 0.74, green: 0.82, blue: 0.95).opacity(0.42)
        default:
            return Color.white.opacity(0.28)
        }
    }

    private func drawStylizedFlower(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, rotation: Double, color: Color) {
        // 5枚の桜花びら
        for i in 0..<5 {
            let angle = rotation + Double(i) * (2.0 * .pi / 5.0)
            var p = Path()
            let c1 = CGPoint(x: center.x + cos(angle - 0.36) * radius * 0.95, y: center.y + sin(angle - 0.36) * radius * 0.95)
            let notch = CGPoint(x: center.x + cos(angle) * radius * 0.76, y: center.y + sin(angle) * radius * 0.76)
            let c2 = CGPoint(x: center.x + cos(angle + 0.36) * radius * 0.95, y: center.y + sin(angle + 0.36) * radius * 0.95)
            let leftMid = CGPoint(x: center.x + cos(angle - 0.52) * radius * 0.45, y: center.y + sin(angle - 0.52) * radius * 0.45)
            let rightMid = CGPoint(x: center.x + cos(angle + 0.52) * radius * 0.45, y: center.y + sin(angle + 0.52) * radius * 0.45)

            p.move(to: center)
            p.addQuadCurve(to: c1, control: leftMid)
            p.addLine(to: notch)
            p.addLine(to: c2)
            p.addQuadCurve(to: center, control: rightMid)
            p.closeSubpath()
            context.fill(p, with: .color(color))
        }

        // 中央の放射状めしべ（動画準拠）
        for i in 0..<8 {
            let a = rotation + Double(i) * (.pi / 4.0)
            var line = Path()
            let tip = CGPoint(x: center.x + cos(a) * radius * 0.34, y: center.y + sin(a) * radius * 0.34)
            line.move(to: center)
            line.addLine(to: tip)
            context.stroke(line, with: .color(Color.white.opacity(0.65)), lineWidth: max(1, radius * 0.025))
            let dot = CGRect(x: tip.x - radius * 0.032, y: tip.y - radius * 0.032, width: radius * 0.064, height: radius * 0.064)
            context.fill(Path(ellipseIn: dot), with: .color(Color.white.opacity(0.75)))
        }
    }
}

// MARK: - バトル VFX オーバーレイ & バナー

struct ActiveBoardVFX: Identifiable, Equatable {
    let id = UUID()
    let kind: String
    let pos: BoardPos?
    let label: String
}

enum BattleBannerKind: Equatable {
    case start
    case victory
    case defeat
}

struct BoardVFXOverlay: View {
    let effects: [ActiveBoardVFX]
    let boardWidth: Int
    let boardHeight: Int
    let cellSize: CGFloat

    var body: some View {
        ZStack {
            ForEach(effects) { fx in
                let center = position(for: fx.pos)
                switch fx.kind {
                case "beam_cyan_white":
                    RoundedRectangle(cornerRadius: 6)
                        .fill(
                            LinearGradient(
                                colors: [Color.cyan.opacity(0.2), Color.white, Color.cyan.opacity(0.95), Color.white, Color.cyan.opacity(0.2)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: cellSize * 0.72, height: CGFloat(boardHeight) * cellSize)
                        .position(x: center.x, y: CGFloat(boardHeight) * cellSize * 0.5)
                        .shadow(color: .cyan, radius: 10)
                case "guts":
                    Circle()
                        .stroke(Color.yellow, lineWidth: 3)
                        .frame(width: cellSize * 1.15, height: cellSize * 1.15)
                        .position(center)
                case "heal":
                    Circle()
                        .stroke(Color.green.opacity(0.9), lineWidth: 3)
                        .frame(width: cellSize * 1.2, height: cellSize * 1.2)
                        .position(center)
                case "destroy", "warning":
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [.white, .yellow, .red.opacity(0.8), .clear],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: cellSize * 0.78
                                )
                            )
                            .frame(width: cellSize * 1.5, height: cellSize * 1.5)
                        Text("⚠️")
                            .font(.system(size: cellSize * 0.45))
                    }
                    .position(center)
                default:
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [.white, .orange.opacity(0.85), .clear],
                                center: .center,
                                startRadius: 1,
                                endRadius: cellSize * 0.62
                            )
                        )
                        .frame(width: cellSize * 1.24, height: cellSize * 1.24)
                        .position(center)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func position(for pos: BoardPos?) -> CGPoint {
        guard let pos else {
            return CGPoint(x: CGFloat(boardWidth) * cellSize * 0.5, y: CGFloat(boardHeight) * cellSize * 0.5)
        }
        return CGPoint(x: (CGFloat(pos.x) + 0.5) * cellSize, y: (CGFloat(pos.y) + 0.5) * cellSize)
    }
}

struct BattleBannerOverlay: View {
    let kind: BattleBannerKind

    var body: some View {
        switch kind {
        case .start:
            OutlinedText(
                text: "開始!!",
                font: .system(size: 56, weight: .black, design: .serif),
                textColor: .black,
                strokeColor: .white,
                lineWidth: 3.5
            )
            .shadow(color: .black.opacity(0.45), radius: 6)
            .allowsHitTesting(false)

        case .victory:
            ZStack {
                Text("勝利")
                    .font(.system(size: 76, weight: .black, design: .serif))
                    .foregroundColor(.white)
                    .blur(radius: 4)
                OutlinedText(
                    text: "勝利",
                    font: .system(size: 76, weight: .black, design: .serif),
                    textColor: Color(red: 0.94, green: 0.56, blue: 0.08),
                    strokeColor: .black,
                    lineWidth: 3.0
                )
            }
            .shadow(color: .white.opacity(0.8), radius: 8)
            .allowsHitTesting(false)

        case .defeat:
            OutlinedText(
                text: "敗北",
                font: .system(size: 72, weight: .black, design: .serif),
                textColor: Color(red: 0.16, green: 0.24, blue: 0.62),
                strokeColor: .white,
                lineWidth: 3.5
            )
            .shadow(color: .black.opacity(0.6), radius: 8)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - 遊び方シート

struct HowToPlaySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section(title: "勝利条件", body: "1. 敵の「王城」の体力を0にする。\n2. 敵の王城以外のすべての駒を破壊する。（Lv17「終末」は全敵駒撃破が条件）")
                    section(title: "ダメージ計算", body: "与えるダメージ = 攻撃力 − 防御力（0未満にはなりません）。\n左上＝攻撃（赤）、右上＝防御（青）、右下＝体力（緑）。0の攻撃・防御は盤面上では非表示になります。")
                    section(title: "操作とパス", body: "持ち駒はありません。自駒をタップすると移動・攻撃先が表示され、もう一度タップして実行します。動かしたくない場合は「パス」で相手へ手番を渡せます。")
                    section(title: "成り・ドラフト", body: "各ステージ勝利後に3枚から1枚を選択し、自動で決まったスロットへ配置されます。詳細パネルの「成りを見る」で成り後の性能を確認できます（多段成りはタップごとに巡回）。")
                    section(title: "裏モードと隠し要素", body: "裏フラグ①（敵王城HP増）と②（自軍王城HP持越・初期10）の両方をONにすると裏ボス「終末」が解禁されます。シークレットはノーマル表モード限定です。")
                }
                .padding()
            }
            .navigationTitle("遊び方")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
        }
    }

    private func section(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

// MARK: - ライセンス / Mod管理 / 拡張設定サブメニューシート

struct LicenseAndSubmenuSheet: View {
    @ObservedObject var viewModel: GameViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showEmbeddedModManager = false

    var body: some View {
        NavigationStack {
            List {
                Section("Mod 管理") {
                    Button {
                        showEmbeddedModManager = true
                    } label: {
                        HStack {
                            Image(systemName: "shippingbox.fill")
                            Text("Mod 管理を開く")
                            Spacer()
                            Text("\(viewModel.loadedMods.filter { $0.enabled }.count)/\(viewModel.loadedMods.count)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text("配置先: Documents/Mods/<pack_id>/")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }

                Section("表示・拡張設定（公式と分離）") {
                    Picker("無効 / 無限表記", selection: Binding(
                        get: { viewModel.settings.infinityNotation },
                        set: { viewModel.updateInfinityNotation($0) }
                    )) {
                        ForEach(InfinityNotation.allCases, id: \.self) { notation in
                            Text(notation.displayName).tag(notation)
                        }
                    }

                    Toggle("妄想駒をプールに含める", isOn: Binding(
                        get: { viewModel.modeConfig.includeFanmadePieces },
                        set: { viewModel.updateIncludeFanmadePieces($0) }
                    ))

                    Picker("ステージパック", selection: Binding(
                        get: { viewModel.modeConfig.stagePack },
                        set: { viewModel.updateStagePack($0) }
                    )) {
                        ForEach(StagePackID.allCases) { pack in
                            Text(pack.displayName).tag(pack)
                        }
                    }
                }

                Section("収録データ") {
                    HStack {
                        Text("公式データ")
                        Spacer()
                        Text("\(viewModel.officialPieceCount)駒 / \(viewModel.officialStageCount)ステージ")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("妄想データ")
                        Spacer()
                        Text("\(viewModel.fanmadePieceCount)駒 / \(viewModel.fanmadeStageCount)ステージ")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                Section("ライセンス・出典") {
                    Text("ShogiLike Standalone Edition は、ローグライク将棋ゲーム『将棋ライク』のルール・データ体系を参考に SwiftUI で独自に再実装した非脱獄 iOS スタンドアロンアプリです。")
                        .font(.caption)
                    Text("参考原作クレジット: こめも / ぺんぎー、参考サウンドクレジット: DOVA-SYNDROME")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("ライセンス・設定")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("閉じる") { dismiss() }
                }
            }
            .sheet(isPresented: $showEmbeddedModManager) {
                ModManagerView(viewModel: viewModel)
            }
        }
    }
}
