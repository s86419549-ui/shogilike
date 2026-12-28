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

// MARK: - 本家準拠 将棋駒シェイプ（肩が浅く底辺が広い五角形）

/// 本家『将棋ライク』iOS実機準拠の正規化五角形座標:
/// (0.50, 0.01) -> (0.84, 0.09) -> (0.98, 0.99) -> (0.02, 0.99) -> (0.16, 0.09)
struct ShogiPieceShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.50, y: h * 0.01))
        path.addLine(to: CGPoint(x: w * 0.84, y: h * 0.09))
        path.addLine(to: CGPoint(x: w * 0.98, y: h * 0.99))
        path.addLine(to: CGPoint(x: w * 0.02, y: h * 0.99))
        path.addLine(to: CGPoint(x: w * 0.16, y: h * 0.09))
        path.closeSubpath()
        return path
    }
}

// MARK: - カラーパレット定数（docs/09 準拠）

enum ShogiPalette {
    static let inkBlack = Color(red: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x11 / 255.0)
    static let promotedRed = Color(red: 0xD9 / 255.0, green: 0x10 / 255.0, blue: 0x10 / 255.0)
    static let statATK = Color(red: 0xE6 / 255.0, green: 0x14 / 255.0, blue: 0x14 / 255.0)
    static let statDEF = Color(red: 0x14 / 255.0, green: 0x55 / 255.0, blue: 0xEB / 255.0)
    static let statHP = Color(red: 0x0F / 255.0, green: 0xA8 / 255.0, blue: 0x28 / 255.0)

    static let gridSlidePink = Color(red: 0xE8 / 255.0, green: 0x78 / 255.0, blue: 0xB8 / 255.0)
    static let gridStepYellow = Color(red: 0xF5 / 255.0, green: 0xD5 / 255.0, blue: 0x3B / 255.0)
    static let gridEffectCyan = Color(red: 0x52 / 255.0, green: 0xDC / 255.0, blue: 0xFA / 255.0)
    static let gridEmptyGray = Color(white: 0.30)

    static let territoryEnemy = Color(red: 0x3A / 255.0, green: 0x1E / 255.0, blue: 0xB8 / 255.0)
    static let territoryPlayer = Color(red: 0xD8 / 255.0, green: 0x28 / 255.0, blue: 0x48 / 255.0)

    static let buttonBlue = Color(red: 0x1E / 255.0, green: 0x50 / 255.0, blue: 0xE6 / 255.0)
    static let buttonRed = Color(red: 0xE6 / 255.0, green: 0x20 / 255.0, blue: 0x20 / 255.0)

    static let logPlayerBlue = Color(red: 0x28 / 255.0, green: 0x68 / 255.0, blue: 0xD8 / 255.0)
    static let logEnemyRed = Color(red: 0xD8 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0)

    static let crimsonBgTop = Color(red: 0x8C / 255.0, green: 0x0A / 255.0, blue: 0x14 / 255.0)
    static let crimsonBgBottom = Color(red: 0xA8 / 255.0, green: 0x12 / 255.0, blue: 0x1E / 255.0)

    static let sliderGoldTop = Color(red: 0xF5 / 255.0, green: 0xA6 / 255.0, blue: 0x23 / 255.0)
    static let sliderGoldBottom = Color(red: 0xE0 / 255.0, green: 0x7B / 255.0, blue: 0x10 / 255.0)
}

// MARK: - レアリティ配色ヘルパー

enum ShogiRarityStyle {
    static func gradient(for rarity: PieceRarity, specialColor: String? = nil) -> LinearGradient {
        switch rarity {
        case .common:
            return LinearGradient(
                colors: [
                    Color(red: 0xF6 / 255.0, green: 0xA9 / 255.0, blue: 0x69 / 255.0),
                    Color(red: 0xF2 / 255.0, green: 0x9D / 255.0, blue: 0x58 / 255.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .silver:
            return LinearGradient(
                colors: [
                    Color(red: 0xF0 / 255.0, green: 0xF3 / 255.0, blue: 0xF7 / 255.0),
                    Color(red: 0xBF / 255.0, green: 0xC7 / 255.0, blue: 0xD0 / 255.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .gold:
            return LinearGradient(
                colors: [
                    Color(red: 0xFC / 255.0, green: 0xE0 / 255.0, blue: 0x4B / 255.0),
                    Color(red: 0xE2 / 255.0, green: 0xA4 / 255.0, blue: 0x14 / 255.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .secret:
            // 縦方向（上→下）の高彩度レインボーグラデーション
            return LinearGradient(
                colors: [
                    Color(red: 0xFF / 255.0, green: 0x40 / 255.0, blue: 0x20 / 255.0),
                    Color(red: 0xFF / 255.0, green: 0xEE / 255.0, blue: 0x20 / 255.0),
                    Color(red: 0x40 / 255.0, green: 0xEE / 255.0, blue: 0x50 / 255.0),
                    Color(red: 0x20 / 255.0, green: 0xE0 / 255.0, blue: 0xFF / 255.0),
                    Color(red: 0x28 / 255.0, green: 0x60 / 255.0, blue: 0xFF / 255.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .specialColor:
            switch specialColor {
            case "crimson":
                // 終末等: 鮮烈な深紅 #E61C1C（黒文字 #111111）
                let crimson = Color(red: 0xE6 / 255.0, green: 0x1C / 255.0, blue: 0x1C / 255.0)
                return LinearGradient(colors: [crimson, crimson], startPoint: .top, endPoint: .bottom)
            case "black":
                return LinearGradient(
                    colors: [Color(red: 0.22, green: 0.21, blue: 0.24), Color(red: 0.10, green: 0.10, blue: 0.12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "navy":
                return LinearGradient(
                    colors: [Color(red: 0.18, green: 0.27, blue: 0.58), Color(red: 0.09, green: 0.13, blue: 0.34)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "purple":
                return LinearGradient(
                    colors: [Color(red: 0.48, green: 0.22, blue: 0.68), Color(red: 0.30, green: 0.12, blue: 0.46)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "white":
                return LinearGradient(
                    colors: [Color.white, Color(red: 0.92, green: 0.94, blue: 0.97)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "brown":
                return LinearGradient(
                    colors: [Color(red: 0.66, green: 0.44, blue: 0.26), Color(red: 0.52, green: 0.32, blue: 0.18)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "orange":
                return LinearGradient(
                    colors: [Color(red: 1.0, green: 0.64, blue: 0.22), Color(red: 0.92, green: 0.48, blue: 0.12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            case "red_white":
                return LinearGradient(
                    colors: [Color(red: 0.92, green: 0.24, blue: 0.24), Color.white],
                    startPoint: .top,
                    endPoint: .bottom
                )
            default:
                return LinearGradient(
                    colors: [
                        Color(red: 0xF6 / 255.0, green: 0xA9 / 255.0, blue: 0x69 / 255.0),
                        Color(red: 0xF2 / 255.0, green: 0x9D / 255.0, blue: 0x58 / 255.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    /// 白文字（#FFFFFF）を使用するのは black / navy / purple 濃色系のみ。
    /// crimson（終末等）は必ず黒文字（#111111）。
    static func usesLightInk(for rarity: PieceRarity, specialColor: String? = nil) -> Bool {
        guard rarity == .specialColor else { return false }
        return specialColor == "black" || specialColor == "navy" || specialColor == "purple"
    }
}

// MARK: - 縦書き駒名（明朝）

private struct VerticalPieceNameView: View {
    let name: String
    let fontSize: CGFloat
    let color: Color

    var body: some View {
        let chars = Array(name)
        VStack(spacing: chars.count >= 3 ? -fontSize * 0.14 : -fontSize * 0.06) {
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

// MARK: - フラット将棋駒ビュー（盤面・ドラフト・詳細・図鑑共通）

/// 本家準拠の完全フラット塗り将棋駒ビュー。
/// - 通常時は枠線なし・ドロップシャドウなし。選択時のみ黄色枠線。
/// - 180°回転するのは駒シルエットと縦書き明朝漢字のみ。
/// - 敵駒の角数値は絶対に反転しない（左上=攻赤, 右上=防青, 右下=体緑）。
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
            let w = geo.size.width
            let h = geo.size.height
            let minDim = min(w, h)
            let isEnemy = (side == .enemy)
            let bodyW = showsStats ? w * 0.84 : w
            let bodyH = showsStats ? h * 0.88 : h
            let charCount = max(1, name.count)
            let baseCharFont = charCount == 1
                ? minDim * (showsStats ? 0.42 : 0.48)
                : (charCount == 2
                    ? minDim * (showsStats ? 0.30 : 0.35)
                    : max(7.0, minDim * 0.22))
            let statFont = max(8.0, minDim * 0.28)
            let statStroke = max(0.85, minDim * 0.036)
            let inkColor: Color = isPromoted
                ? ShogiPalette.promotedRed
                : (ShogiRarityStyle.usesLightInk(for: rarity, specialColor: specialColor) ? .white : ShogiPalette.inkBlack)

            ZStack {
                // 駒本体（完全フラット塗り・影なし・通常枠線なし）
                ZStack {
                    ShogiPieceShape()
                        .fill(ShogiRarityStyle.gradient(for: rarity, specialColor: specialColor))
                        .overlay(
                            Group {
                                if isSelected {
                                    ShogiPieceShape()
                                        .stroke(Color.yellow, lineWidth: 3.0)
                                }
                            }
                        )
                        .rotationEffect(.degrees(isEnemy ? 180 : 0))

                    VerticalPieceNameView(name: name, fontSize: baseCharFont, color: inkColor)
                        .offset(y: isEnemy ? -bodyH * 0.04 : bodyH * 0.04)
                        .rotationEffect(.degrees(isEnemy ? 180 : 0))
                }
                .frame(width: bodyW, height: bodyH)
                .scaleEffect(isSelected ? 1.04 : 1.0)

                // 四隅数値（味方・敵ともに絶対に反転しない正立固定・桁数自動縮小）
                if showsStats {
                    statCornerOverlay(
                        atk: atkText,
                        def: defText,
                        hp: hpText,
                        baseFontSize: statFont,
                        strokeWidth: statStroke
                    )
                }
            }
            .frame(width: w, height: h)
        }
    }

    private func scaledStatFontSize(_ text: String, base: CGFloat) -> CGFloat {
        let len = text.count
        let scale: CGFloat
        if len <= 1 {
            scale = 1.0
        } else if len == 2 {
            scale = 0.86
        } else if len == 3 {
            scale = 0.68
        } else {
            scale = 0.52
        }
        return max(6.5, base * scale)
    }

    @ViewBuilder
    private func statCornerOverlay(
        atk: String?,
        def: String?,
        hp: String?,
        baseFontSize: CGFloat,
        strokeWidth: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let atk {
                    OutlinedText(
                        text: atk,
                        font: .system(size: scaledStatFontSize(atk, base: baseFontSize), weight: .black, design: .default),
                        textColor: ShogiPalette.statATK,
                        strokeColor: .white,
                        lineWidth: strokeWidth
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                }
                Spacer(minLength: 0)
                if let def {
                    OutlinedText(
                        text: def,
                        font: .system(size: scaledStatFontSize(def, base: baseFontSize), weight: .black, design: .default),
                        textColor: ShogiPalette.statDEF,
                        strokeColor: .white,
                        lineWidth: strokeWidth
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                if let hp {
                    OutlinedText(
                        text: hp,
                        font: .system(size: scaledStatFontSize(hp, base: baseFontSize), weight: .black, design: .default),
                        textColor: ShogiPalette.statHP,
                        strokeColor: .white,
                        lineWidth: strokeWidth
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                }
            }
        }
        .padding(.horizontal, 1)
        .padding(.vertical, 0.5)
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

// MARK: - 7×7 移動範囲グリッド（相対座標 -3...3）

/// 本家実機準拠の 7×7 移動範囲グリッド。
/// - 中央 (0,0): 濃灰背景＋ミニ橙将棋駒アイコン
/// - 走り（スライド k = 1...3）: ピンクマゼンタ #E878B8
/// - 1歩・跳躍・全マス移動（葬送含む）: 黄色 #F5D53B
/// - 特殊効果範囲: シアン #52DCFA
/// - 空マス: Color(white: 0.24) + 全セル 0.75pt 白罫線
struct MoveRangeGridView: View {
    let definition: PieceDefinition
    var cellSize: CGFloat = 13.5
    var isEnemy: Bool = false

    var body: some View {
        let stepSet = Set(definition.moves.map { isEnemy ? GridOffset(-$0.dx, -$0.dy) : $0 })
        let effectSet = Set(definition.effectRange.map { isEnemy ? GridOffset(-$0.dx, -$0.dy) : $0 })
        let slideSet = computeSlideCells()
        let isSousou = (definition.id == "official:piece:sousou")

        VStack(spacing: 0) {
            ForEach(-3...3, id: \.self) { dy in
                HStack(spacing: 0) {
                    ForEach(-3...3, id: \.self) { dx in
                        let off = GridOffset(dx, dy)
                        let isCenter = (dx == 0 && dy == 0)
                        ZStack {
                            Rectangle()
                                .fill(
                                    cellColor(
                                        off: off,
                                        isCenter: isCenter,
                                        isSousou: isSousou,
                                        stepSet: stepSet,
                                        slideSet: slideSet,
                                        effectSet: effectSet
                                    )
                                )
                            if isCenter {
                                ShogiPieceShape()
                                    .fill(Color(red: 0xF6 / 255.0, green: 0xA9 / 255.0, blue: 0x69 / 255.0))
                                    .padding(1.2)
                                    .rotationEffect(.degrees(isEnemy ? 180 : 0))
                            }
                        }
                        .frame(width: cellSize, height: cellSize)
                        .overlay(
                            Rectangle()
                                .stroke(Color.white, lineWidth: 0.75)
                        )
                    }
                }
            }
        }
        .frame(width: cellSize * 7, height: cellSize * 7)
        .background(ShogiPalette.gridEmptyGray)
        .overlay(Rectangle().stroke(Color.white, lineWidth: 0.75))
        .id("\(definition.id)-\(isEnemy)")
    }

    private func computeSlideCells() -> Set<GridOffset> {
        var result: Set<GridOffset> = []
        for dir in definition.slideDirections {
            let ddx = isEnemy ? -dir.dx : dir.dx
            let ddy = isEnemy ? -dir.dy : dir.dy
            for k in 1...3 {
                let x = ddx * k
                let y = ddy * k
                if abs(x) <= 3 && abs(y) <= 3 {
                    result.insert(GridOffset(x, y))
                }
            }
        }
        return result
    }

    private func cellColor(
        off: GridOffset,
        isCenter: Bool,
        isSousou: Bool,
        stepSet: Set<GridOffset>,
        slideSet: Set<GridOffset>,
        effectSet: Set<GridOffset>
    ) -> Color {
        if isCenter { return ShogiPalette.gridEmptyGray }
        if isSousou { return ShogiPalette.gridStepYellow }
        if effectSet.contains(off) { return ShogiPalette.gridEffectCyan }
        if slideSet.contains(off) { return ShogiPalette.gridSlidePink }
        if definition.canMoveAnywhere || stepSet.contains(off) { return ShogiPalette.gridStepYellow }
        return ShogiPalette.gridEmptyGray
    }
}

// MARK: - 駒詳細パネル（BattleView / DraftView / EncyclopediaView 共通）

private struct ScrollContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// 濃色半透明角丸＋白枠の詳細パネル。
/// - 左: 数値なしミニ駒アイコン＋全白文字（攻撃：/ 防御：/ 体力：、右揃え、RGB色分けなし）
/// - 中: 7×7 移動範囲グリッド
/// - 右: 白文字左揃え説明文＋長文時は右端に太めの白丸縦スクロールバー
/// - 右端タブ: 成り先がある場合のみ縦書き白枠角丸カプセル「成りを見る」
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

    @State private var textContentHeight: CGFloat = 0
    @State private var textOffsetY: CGFloat = 0

    var body: some View {
        let viewportHeight = max(40, panelHeight - 16)
        HStack(spacing: 6) {
            // 左: 数値なしミニ駒アイコン + 全白文字の縦並びステータス（左端切れ防止幅 88）
            VStack(spacing: 3) {
                ShogiPieceView.from(
                    definition: definition,
                    isPromoted: isPromoted,
                    showsStats: false
                )
                .frame(width: 38, height: 42)

                VStack(alignment: .leading, spacing: 1) {
                    statRow(label: "攻撃：", value: atkDisplay)
                    statRow(label: "防御：", value: defDisplay)
                    statRow(label: "体力：", value: hpDisplay)
                }
            }
            .frame(width: 88)

            // 中央: 7×7 移動範囲グリッド
            MoveRangeGridView(
                definition: definition,
                cellSize: min(13.0, (panelHeight - 18) / 7.0),
                isEnemy: isEnemy
            )

            // 右: 白文字・左揃えの説明文 + 太めの白丸縦スクロールバー
            HStack(spacing: 3) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(definition.displayName)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(isPromoted ? Color(red: 1.0, green: 0.48, blue: 0.48) : .white)
                            if isPreviewingPromotion {
                                Text("成り")
                                    .font(.system(size: 8, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.white.opacity(0.24), in: Capsule())
                                    .foregroundColor(.white)
                            }
                            if definition.source == .fanmade {
                                Text("妄想")
                                    .font(.system(size: 8, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.pink.opacity(0.75), in: Capsule())
                                    .foregroundColor(.white)
                            }
                        }

                        if !resistanceBadges.isEmpty {
                            Text(resistanceBadges.joined(separator: " / "))
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundColor(.white.opacity(0.88))
                        }

                        Text(definition.abilityText.isEmpty ? "通常の移動駒。" : definition.abilityText)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        GeometryReader { inner in
                            Color.clear
                                .preference(key: ScrollContentHeightKey.self, value: inner.size.height)
                                .preference(key: ScrollOffsetKey.self, value: inner.frame(in: .named("detailScroll")).minY)
                        }
                    )
                }
                .coordinateSpace(name: "detailScroll")
                .frame(height: viewportHeight)
                .onPreferenceChange(ScrollContentHeightKey.self) { h in
                    textContentHeight = h
                }
                .onPreferenceChange(ScrollOffsetKey.self) { y in
                    textOffsetY = y
                }

                // 長文時のみ太めの白丸縦スクロールバーを表示
                if textContentHeight > viewportHeight + 2 {
                    GeometryReader { _ in
                        let ratio = min(1.0, viewportHeight / max(textContentHeight, 1))
                        let thumbH = max(18, viewportHeight * ratio)
                        let maxScroll = max(1, textContentHeight - viewportHeight)
                        let progress = min(max(-textOffsetY / maxScroll, 0), 1)
                        let thumbY = (viewportHeight - thumbH) * progress

                        ZStack(alignment: .top) {
                            Capsule()
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 4.5, height: viewportHeight)
                            Capsule()
                                .fill(Color.white)
                                .frame(width: 4.5, height: thumbH)
                                .offset(y: thumbY)
                        }
                    }
                    .frame(width: 5, height: viewportHeight)
                }
            }

            // 右端タブ: 縦書き白枠角丸カプセル「成りを見る」
            if hasPromotionChain {
                Button(action: onCyclePromotion) {
                    VStack(spacing: 1.5) {
                        ForEach(Array("成りを見る").enumerated(), id: \.offset) { _, ch in
                            Text(String(ch))
                                .font(.system(size: 9.5, weight: .bold))
                        }
                    }
                    .foregroundColor(.white)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 4.5)
                    .background(Color.black.opacity(0.35), in: Capsule())
                    .overlay(Capsule().stroke(Color.white, lineWidth: 1.25))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(height: panelHeight)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white, lineWidth: 1.5))
    }

    private func statRow(label: String, value: String) -> some View {
        HStack(spacing: 0) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(.white)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 2)
            Text(value)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }
}

// MARK: - オレンジゴールドトラック＆白丸つまみスライダー

struct OrangeShogiSlider: View {
    let label: String
    @Binding var value: Double
    var trackWidth: CGFloat = 78

    var body: some View {
        HStack(spacing: 6) {
            OutlinedText(
                text: label,
                font: .system(size: 11.5, weight: .black),
                textColor: .white,
                strokeColor: .black,
                lineWidth: 1.3
            )
            .frame(width: 32, alignment: .leading)

            GeometryReader { geo in
                let w = geo.size.width
                let clamped = min(max(value, 0), 1)
                let thumbSize: CGFloat = 14
                let usableW = max(1, w - thumbSize)
                let thumbX = thumbSize * 0.5 + usableW * CGFloat(clamped)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.45))
                        .frame(height: 6)
                        .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 0.7))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [ShogiPalette.sliderGoldTop, ShogiPalette.sliderGoldBottom],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(6, thumbX), height: 6)

                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: 0.8))
                        .frame(width: thumbSize, height: thumbSize)
                        .position(x: thumbX, y: geo.size.height * 0.5)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let raw = (gesture.location.x - thumbSize * 0.5) / usableW
                            value = Double(min(max(raw, 0), 1))
                        }
                )
            }
            .frame(width: trackWidth, height: 18)
        }
    }
}

// MARK: - ステージ別 和風桜背景（本物の5枚花弁切れ込み桜＋舞う花びら）

struct JapaneseFloralBackgroundView: View {
    let theme: BackgroundTheme
    var level: Int? = nil

    var body: some View {
        ZStack {
            gradient(for: theme, level: level)
            Canvas { context, size in
                let flowerColor = petalColor(for: theme, level: level)
                // 右上・左上・右下・左下の5枚花弁桜シルエット
                drawSakuraBlossom(
                    in: &context,
                    center: CGPoint(x: size.width * 0.88, y: size.height * 0.14),
                    radius: size.width * 0.25,
                    rotation: 0.42,
                    color: flowerColor
                )
                drawSakuraBlossom(
                    in: &context,
                    center: CGPoint(x: size.width * 0.12, y: size.height * 0.11),
                    radius: size.width * 0.14,
                    rotation: 0.18,
                    color: flowerColor.opacity(0.72)
                )
                drawSakuraBlossom(
                    in: &context,
                    center: CGPoint(x: size.width * 0.86, y: size.height * 0.88),
                    radius: size.width * 0.19,
                    rotation: 1.02,
                    color: flowerColor.opacity(0.75)
                )
                // 左下: 柔らかい大小の桜の重なり（鋭角スターバースト廃止）
                drawSakuraBlossom(
                    in: &context,
                    center: CGPoint(x: size.width * 0.10, y: size.height * 0.86),
                    radius: size.width * 0.26,
                    rotation: 0.65,
                    color: flowerColor.opacity(0.95)
                )
                drawSakuraBlossom(
                    in: &context,
                    center: CGPoint(x: size.width * 0.26, y: size.height * 0.94),
                    radius: size.width * 0.13,
                    rotation: 0.12,
                    color: flowerColor.opacity(0.65)
                )

                // 舞う単体花びら
                let petals: [(CGFloat, CGFloat, CGFloat, Double, Double)] = [
                    (0.32, 0.08, 0.045, 0.6, 0.62),
                    (0.66, 0.24, 0.036, 1.8, 0.55),
                    (0.18, 0.40, 0.042, 2.5, 0.48),
                    (0.84, 0.52, 0.038, 0.9, 0.52),
                    (0.46, 0.72, 0.040, 3.1, 0.46),
                    (0.62, 0.91, 0.046, 1.2, 0.58),
                    (0.06, 0.64, 0.034, 2.1, 0.50)
                ]
                for (rx, ry, rr, rot, alpha) in petals {
                    drawDriftingPetal(
                        in: &context,
                        center: CGPoint(x: size.width * rx, y: size.height * ry),
                        length: size.width * rr,
                        rotation: rot,
                        color: flowerColor.opacity(alpha)
                    )
                }
            }
        }
        .ignoresSafeArea()
    }

    private func gradient(for theme: BackgroundTheme, level: Int?) -> LinearGradient {
        if let level {
            switch level {
            case 1...3:
                return LinearGradient(
                    colors: [Color(red: 0.99, green: 0.78, blue: 0.88), Color(red: 0.94, green: 0.56, blue: 0.76)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            case 4...5:
                return LinearGradient(
                    colors: [Color(red: 0.82, green: 0.62, blue: 0.95), Color(red: 0.66, green: 0.38, blue: 0.82)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            case 6...10:
                return LinearGradient(
                    colors: [Color(red: 0.46, green: 0.58, blue: 0.98), Color(red: 0.28, green: 0.34, blue: 0.80)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            case 11...13:
                return LinearGradient(
                    colors: [Color(red: 0.24, green: 0.28, blue: 0.68), Color(red: 0.10, green: 0.13, blue: 0.42)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            case 14...16:
                return LinearGradient(
                    colors: [ShogiPalette.crimsonBgTop, ShogiPalette.crimsonBgBottom],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            case 17:
                return LinearGradient(
                    colors: [Color(red: 0.98, green: 0.99, blue: 1.00), Color(red: 0.86, green: 0.89, blue: 0.94)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            default:
                break
            }
        }
        switch theme {
        case .pinkMagenta:
            return LinearGradient(colors: [Color(red: 0.99, green: 0.78, blue: 0.88), Color(red: 0.94, green: 0.56, blue: 0.76)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .purpleLavender:
            return LinearGradient(colors: [Color(red: 0.82, green: 0.62, blue: 0.95), Color(red: 0.66, green: 0.38, blue: 0.82)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .blueViolet:
            return LinearGradient(colors: [Color(red: 0.46, green: 0.58, blue: 0.98), Color(red: 0.28, green: 0.34, blue: 0.80)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .deepIndigo:
            return LinearGradient(colors: [Color(red: 0.24, green: 0.28, blue: 0.68), Color(red: 0.10, green: 0.13, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .crimsonSakura:
            return LinearGradient(colors: [ShogiPalette.crimsonBgTop, ShogiPalette.crimsonBgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .endgameWhiteSakura:
            return LinearGradient(colors: [Color(red: 0.98, green: 0.99, blue: 1.00), Color(red: 0.86, green: 0.89, blue: 0.94)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func petalColor(for theme: BackgroundTheme, level: Int?) -> Color {
        if level == 17 || theme == .endgameWhiteSakura {
            return Color(red: 0.74, green: 0.80, blue: 0.92).opacity(0.48)
        }
        return Color.white.opacity(0.28)
    }

    private func sakuraPetalPath(center: CGPoint, radius: CGFloat, angle: Double) -> Path {
        func pt(_ r: CGFloat, _ da: Double) -> CGPoint {
            let a = angle + da
            return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
        }
        var p = Path()
        let base = pt(radius * 0.10, 0)
        p.move(to: base)
        p.addCurve(
            to: pt(radius * 0.98, -0.22),
            control1: pt(radius * 0.34, -0.56),
            control2: pt(radius * 0.86, -0.56)
        )
        // 花弁先端の柔らかな桜の切れ込み（ハート型）
        p.addQuadCurve(
            to: pt(radius * 0.78, 0.0),
            control: pt(radius * 0.92, -0.06)
        )
        p.addQuadCurve(
            to: pt(radius * 0.98, 0.22),
            control: pt(radius * 0.92, 0.06)
        )
        p.addCurve(
            to: base,
            control1: pt(radius * 0.86, 0.56),
            control2: pt(radius * 0.34, 0.56)
        )
        p.closeSubpath()
        return p
    }

    private func drawSakuraBlossom(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, rotation: Double, color: Color) {
        for i in 0..<5 {
            let angle = rotation + Double(i) * (2.0 * .pi / 5.0)
            let petal = sakuraPetalPath(center: center, radius: radius, angle: angle)
            context.fill(petal, with: .color(color))
        }
        // 中央の繊細な花芯・おしべ
        let coreR = max(2.0, radius * 0.10)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(color.opacity(0.65))
        )
        for i in 0..<5 {
            let a = rotation + Double(i) * (2.0 * .pi / 5.0) + 0.31
            let sx = center.x + cos(a) * radius * 0.26
            let sy = center.y + sin(a) * radius * 0.26
            let dotR = max(1.2, radius * 0.032)
            context.fill(
                Path(ellipseIn: CGRect(x: sx - dotR, y: sy - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(color.opacity(0.85))
            )
        }
    }

    private func drawDriftingPetal(in context: inout GraphicsContext, center: CGPoint, length: CGFloat, rotation: Double, color: Color) {
        let offsetCenter = CGPoint(x: center.x - cos(rotation) * length * 0.45, y: center.y - sin(rotation) * length * 0.45)
        let p = sakuraPetalPath(center: offsetCenter, radius: length, angle: rotation)
        context.fill(p, with: .color(color))
    }
}

// MARK: - バトル VFX オーバーレイ（20fps実測準拠）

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
    var isFastMode: Bool = false

    var body: some View {
        ZStack {
            ForEach(effects) { fx in
                let center = position(for: fx.pos)
                switch fx.kind {
                case "beam_cyan_white":
                    BeamPillarVFX(height: CGFloat(boardHeight) * cellSize, width: cellSize * 0.80, isFastMode: isFastMode)
                        .position(x: center.x, y: CGFloat(boardHeight) * cellSize * 0.5)

                case "heal", "buff":
                    RadialGlowOrbVFX(size: cellSize * 1.4, isFastMode: isFastMode)
                        .position(center)

                case "promote", "transform":
                    PromoteFlashVFX(size: cellSize * 1.15, isFastMode: isFastMode)
                        .position(center)

                case "destroy":
                    ExplosionCloudVFX(size: cellSize * 1.65, isFastMode: isFastMode)
                        .position(center)

                case "guts":
                    GutsRingVFX(size: cellSize * 1.25, isFastMode: isFastMode)
                        .position(center)

                case "evade":
                    EvadeTrailVFX(size: cellSize * 0.95, isFastMode: isFastMode)
                        .position(center)

                case "warning":
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [.white, .yellow, .red.opacity(0.75), .clear], center: .center, startRadius: 2, endRadius: cellSize * 0.8))
                            .frame(width: cellSize * 1.5, height: cellSize * 1.5)
                        Text("⚠️")
                            .font(.system(size: cellSize * 0.52))
                    }
                    .position(center)

                default: // "attack_hit"
                    AttackSlashVFX(size: cellSize, label: fx.label, isFastMode: isFastMode)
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

/// 回復・バフ・能力発動: 白〜淡黄の放射グロー球 (scale 0.3 → 1.25, 0.28s)
private struct RadialGlowOrbVFX: View {
    let size: CGFloat
    let isFastMode: Bool
    @State private var expanded = false
    @State private var fading = false

    var body: some View {
        let hold = isFastMode ? 0.03 : 0.06
        let dur = isFastMode ? 0.11 : 0.22
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color.white, Color(red: 1.0, green: 0.96, blue: 0.62).opacity(0.92), Color.clear],
                    center: .center,
                    startRadius: 1,
                    endRadius: size * 0.5
                )
            )
            .frame(width: size, height: size)
            .scaleEffect(expanded ? 1.25 : 0.30)
            .opacity(fading ? 0.0 : 0.98)
            .onAppear {
                withAnimation(.easeOut(duration: dur + hold)) {
                    expanded = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                    withAnimation(.easeOut(duration: dur)) {
                        fading = true
                    }
                }
            }
    }
}

/// 成り・変化: 着地と同時のピンク〜白フラッシュ (0.18s)
private struct PromoteFlashVFX: View {
    let size: CGFloat
    let isFastMode: Bool
    @State private var animate = false
    @State private var fading = false

    var body: some View {
        let hold = isFastMode ? 0.025 : 0.05
        let dur = isFastMode ? 0.07 : 0.13
        Rectangle()
            .fill(
                RadialGradient(
                    colors: [Color.white, Color(red: 1.0, green: 0.56, blue: 0.84).opacity(0.92), Color.clear],
                    center: .center,
                    startRadius: 1,
                    endRadius: size * 0.55
                )
            )
            .frame(width: size, height: size)
            .scaleEffect(animate ? 1.18 : 0.68)
            .opacity(fading ? 0.0 : 1.0)
            .onAppear {
                withAnimation(.easeOut(duration: dur + hold)) {
                    animate = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                    withAnimation(.easeOut(duration: dur)) {
                        fading = true
                    }
                }
            }
    }
}

/// 通常攻撃: 白〜ピンク斬撃 + 橙白スパーク + フローティングダメージ数値 (0.28s)
private struct AttackSlashVFX: View {
    let size: CGFloat
    let label: String
    let isFastMode: Bool
    @State private var progress = false
    @State private var fading = false

    var body: some View {
        let hold = isFastMode ? 0.03 : 0.06
        let dur = isFastMode ? 0.09 : 0.22
        ZStack {
            // 斜め白〜ピンク斬撃
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.0), Color.white, Color(red: 1.0, green: 0.48, blue: 0.78), Color.white.opacity(0.0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: size * (progress ? 1.42 : 0.45), height: max(5, size * 0.14))
                .rotationEffect(.degrees(-42))
                .opacity(fading ? 0.0 : 1.0)

            // 橙白スパーク
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white, Color.orange.opacity(0.95), .clear],
                        center: .center,
                        startRadius: 1,
                        endRadius: size * 0.48
                    )
                )
                .frame(width: size * 0.96, height: size * 0.96)
                .scaleEffect(progress ? 1.24 : 0.45)
                .opacity(fading ? 0.0 : 0.95)

            // フローティングダメージ数値ポップアップ
            if !label.isEmpty {
                OutlinedText(
                    text: label,
                    font: .system(size: max(13, size * 0.38), weight: .black),
                    textColor: Color(red: 1.0, green: 0.96, blue: 0.42),
                    strokeColor: .black,
                    lineWidth: 2.0
                )
                .offset(y: progress ? -size * 0.62 : -size * 0.10)
                .opacity(fading ? 0.0 : 1.0)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: dur + hold)) {
                progress = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                withAnimation(.easeOut(duration: dur)) {
                    fading = true
                }
            }
        }
    }
}

/// 撃破・破壊・地雷爆発: 橙黄〜白フラッシュ＋炎＆煙爆発クラウド (0.32s)
private struct ExplosionCloudVFX: View {
    let size: CGFloat
    let isFastMode: Bool
    @State private var burst = false
    @State private var fading = false

    var body: some View {
        let hold = isFastMode ? 0.03 : 0.06
        let dur = isFastMode ? 0.11 : 0.26
        ZStack {
            // 淡灰の煙クラウド
            Circle()
                .fill(Color(white: 0.88).opacity(0.84))
                .frame(width: size * 0.98, height: size * 0.98)
                .scaleEffect(burst ? 1.32 : 0.38)
                .opacity(fading ? 0.0 : 0.90)
            // 炎コア
            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white, Color.yellow, Color.orange, Color.red.opacity(0.90), .clear],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.50
                    )
                )
                .frame(width: size, height: size)
                .scaleEffect(burst ? 1.18 : 0.30)
                .opacity(fading ? 0.0 : 1.0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: dur + hold)) {
                burst = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                withAnimation(.easeOut(duration: dur)) {
                    fading = true
                }
            }
        }
    }
}

/// 極大ビーム（一撃・五条・葬送）: 垂直シアン〜白レーザービーム柱 (0.45s)
private struct BeamPillarVFX: View {
    let height: CGFloat
    let width: CGFloat
    let isFastMode: Bool
    @State private var active = false
    @State private var fading = false

    var body: some View {
        let hold = isFastMode ? 0.04 : 0.09
        let dur = isFastMode ? 0.14 : 0.36
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        Color.cyan.opacity(0.0),
                        Color.cyan.opacity(0.98),
                        Color.white,
                        Color.cyan.opacity(0.98),
                        Color.cyan.opacity(0.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: width * (active ? 0.22 : 1.25), height: height)
            .opacity(fading ? 0.0 : 1.0)
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
                    withAnimation(.easeOut(duration: dur)) {
                        active = true
                        fading = true
                    }
                }
            }
    }
}

private struct GutsRingVFX: View {
    let size: CGFloat
    let isFastMode: Bool
    @State private var animate = false

    var body: some View {
        Circle()
            .stroke(Color(red: 1.0, green: 0.90, blue: 0.30), lineWidth: 3.5)
            .frame(width: size, height: size)
            .scaleEffect(animate ? 1.3 : 0.7)
            .opacity(animate ? 0.0 : 1.0)
            .onAppear {
                withAnimation(.easeOut(duration: isFastMode ? 0.12 : 0.28)) {
                    animate = true
                }
            }
    }
}

private struct EvadeTrailVFX: View {
    let size: CGFloat
    let isFastMode: Bool
    @State private var animate = false

    var body: some View {
        ShogiPieceShape()
            .fill(Color.white.opacity(0.65))
            .frame(width: size * 0.75, height: size * 0.85)
            .scaleEffect(animate ? 1.25 : 0.9)
            .opacity(animate ? 0.0 : 0.7)
            .onAppear {
                withAnimation(.easeOut(duration: isFastMode ? 0.10 : 0.22)) {
                    animate = true
                }
            }
    }
}

// MARK: - 開始!! 4段階演出（20fps実測タイムライン）

private struct DiagonalHalfClipShape: Shape {
    let isUpperRight: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let topX = rect.minX + rect.width * 0.30
        let bottomX = rect.minX + rect.width * 0.68
        if isUpperRight {
            p.move(to: CGPoint(x: topX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: bottomX, y: rect.maxY))
            p.closeSubpath()
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: topX, y: rect.minY))
            p.addLine(to: CGPoint(x: bottomX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
        return p
    }
}

/// ドラフト「決定」直後の「開始!!」4段階演出:
/// 0.00〜0.15s: scale 0.5 → 1.0 ズームイン
/// 0.15〜0.25s: 背後から半透明白拡大残像エコー (1.0 → 1.35, opacity 0.5 → 0)
/// 0.25〜0.60s: 0.35s 静止ホールド
/// 0.60〜0.85s: 斜め斬撃線で2分割（右上「始!!」上移動、左下「開始」下移動＆フェードアウト）
struct StartSlashBannerView: View {
    var isFastMode: Bool = false

    @State private var mainScale: CGFloat = 0.5
    @State private var mainOpacity: Double = 0.0
    @State private var echoScale: CGFloat = 1.0
    @State private var echoOpacity: Double = 0.0
    @State private var splitOffset: CGFloat = 0.0
    @State private var splitOpacity: Double = 1.0
    @State private var backdropOpacity: Double = 0.55
    @State private var slashOpacity: Double = 0.0

    var body: some View {
        let scale = isFastMode ? 0.45 : 1.0
        ZStack {
            Color.black.opacity(backdropOpacity)
                .ignoresSafeArea()

            // 半透明の白拡大残像エコー
            startWord(textColor: .white, strokeColor: .white)
                .scaleEffect(echoScale)
                .opacity(echoOpacity)

            // 斜め斬撃線で2分割される本体
            ZStack {
                startWord(textColor: .white, strokeColor: .black)
                    .mask(
                        DiagonalHalfClipShape(isUpperRight: true)
                    )
                    .offset(x: splitOffset * 0.24, y: -splitOffset)

                startWord(textColor: .white, strokeColor: .black)
                    .mask(
                        DiagonalHalfClipShape(isUpperRight: false)
                    )
                    .offset(x: -splitOffset * 0.24, y: splitOffset)

                // 斜め白斬撃フラッシュ線
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white, .white, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 150, height: 5)
                    .rotationEffect(.degrees(64))
                    .opacity(slashOpacity)
            }
            .scaleEffect(mainScale)
            .opacity(mainOpacity * splitOpacity)
        }
        .allowsHitTesting(false)
        .onAppear {
            // Phase 1: 0.00〜0.15s ズームイン
            withAnimation(.easeOut(duration: 0.15 * scale)) {
                mainScale = 1.0
                mainOpacity = 1.0
            }
            // Phase 2: 0.15〜0.25s 白残像エコー拡散
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15 * scale) {
                echoOpacity = 0.50
                withAnimation(.easeOut(duration: 0.10 * scale)) {
                    echoScale = 1.35
                    echoOpacity = 0.0
                }
            }
            // Phase 3 (0.25〜0.60s 静止ホールド) → Phase 4 (0.60〜0.85s 斜め斬撃分割)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.60 * scale) {
                slashOpacity = 0.95
                withAnimation(.easeOut(duration: 0.12 * scale)) {
                    slashOpacity = 0.0
                }
                withAnimation(.easeIn(duration: 0.25 * scale)) {
                    splitOffset = 58
                    splitOpacity = 0.0
                    backdropOpacity = 0.0
                }
            }
        }
    }

    private func startWord(textColor: Color, strokeColor: Color) -> some View {
        OutlinedText(
            text: "開始!!",
            font: .system(size: 62, weight: .black, design: .serif),
            textColor: textColor,
            strokeColor: strokeColor,
            lineWidth: 3.6
        )
        .italic()
    }
}

// MARK: - 勝利シャインスイープバナー（ドラフト背景残留対応）

struct VictoryShineBannerView: View {
    var isFastMode: Bool = false
    @State private var shineProgress: CGFloat = -0.8

    var body: some View {
        let baseText = OutlinedText(
            text: "勝利",
            font: .system(size: 86, weight: .black, design: .serif),
            textColor: Color(red: 0.96, green: 0.42, blue: 0.08),
            strokeColor: .black,
            lineWidth: 3.8
        )

        ZStack {
            baseText
            // 斜め白光沢（シャイン）が左→右へ掃引
            GeometryReader { geo in
                let w = geo.size.width
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.90), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w * 0.36)
                    .rotationEffect(.degrees(22))
                    .offset(x: w * shineProgress)
            }
            .mask(
                Text("勝利")
                    .font(.system(size: 86, weight: .black, design: .serif))
            )
        }
        .frame(width: 240, height: 110)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeInOut(duration: isFastMode ? 0.45 : 1.05)) {
                shineProgress = 1.45
            }
        }
    }
}

// MARK: - バトルバナーラッパー

struct BattleBannerOverlay: View {
    let kind: BattleBannerKind
    var isFastMode: Bool = false

    var body: some View {
        switch kind {
        case .start:
            StartSlashBannerView(isFastMode: isFastMode)
        case .victory:
            VictoryShineBannerView(isFastMode: isFastMode)
        case .defeat:
            OutlinedText(
                text: "敗北",
                font: .system(size: 76, weight: .black, design: .serif),
                textColor: Color(red: 0.16, green: 0.28, blue: 0.72),
                strokeColor: .white,
                lineWidth: 3.8
            )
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
                    section(title: "操作と警告表示", body: "自駒をタップすると移動先（黄色）・攻撃先（赤ピンク）が表示されます。黄色のうち ⚠️ が重なるマスは敵の次ターン攻撃圏内です。地雷・毒沼などの危険マスにも ⚠️ が常時表示されます。")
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
        .tint(Color(red: 0.78, green: 0.16, blue: 0.16))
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
                    Text("同梱音源: MIDI → FluidSynth (GM SoundFont) → FFmpeg 192kbps MP3 自作アレンジ")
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
        .tint(Color(red: 0.78, green: 0.16, blue: 0.16))
    }
}
