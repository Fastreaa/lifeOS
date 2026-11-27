import SwiftUI

/// Estado de ánimo de Choppa. Nunca se muestra triste ni enfadado: LifeOS no
/// culpa a nadie (D-032).
enum SpiritMood: Equatable {
    /// Respira tranquilo.
    case calm
    /// Pensando: su luz gira y brilla más.
    case thinking
    /// Contento: ojos sonrientes y mejillas.
    case happy
    /// De noche: ojos entrecerrados y una "z".
    case sleepy
}

/// Choppa, un espíritu de luz dibujado con formas de SwiftUI. El volumen se
/// simula con degradados radiales, un núcleo brillante, borde de luz y un
/// reflejo. Sustituible más adelante por un modelo 3D real (D-031).
struct LightSpiritView: View {
    let mood: SpiritMood
    var size: CGFloat = 64

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            spirit(at: time)
        }
        .frame(width: size * 1.5, height: size * 1.5)
        .accessibilityHidden(true)
    }

    // MARK: - Dibujo

    private func spirit(at time: TimeInterval) -> some View {
        let speed = mood == .thinking ? 3.2 : (mood == .sleepy ? 0.9 : 1.8)
        let breath = 1 + 0.035 * sin(time * speed)
        let float = mood == .sleepy ? 1.0 * sin(time * 0.8) : 2.5 * sin(time * 1.4)
        let blinking = mood != .sleepy && time.truncatingRemainder(dividingBy: 4.2) < 0.13

        return ZStack {
            // Halo exterior.
            Circle()
                .fill(RadialGradient(
                    colors: [Self.glow.opacity(mood == .thinking ? 0.75 : 0.5), Self.glow.opacity(0)],
                    center: .center, startRadius: size * 0.25, endRadius: size * 0.75
                ))
                .frame(width: size * 1.5, height: size * 1.5)
                .scaleEffect(mood == .thinking ? breath * 1.06 : breath)

            if mood == .thinking {
                orbitingSparks(at: time)
            }

            // Cuerpo de luz con volumen.
            Circle()
                .fill(RadialGradient(
                    colors: [.white, Self.light, Color.lifeAccent, Self.deep],
                    center: UnitPoint(x: 0.36, y: 0.3),
                    startRadius: size * 0.02, endRadius: size * 0.62
                ))
                .frame(width: size, height: size)
                .overlay {
                    // Núcleo que late.
                    Circle()
                        .fill(Color.white.opacity(mood == .thinking ? 0.55 : 0.35))
                        .frame(width: size * 0.42, height: size * 0.42)
                        .blur(radius: size * 0.1)
                        .offset(y: size * 0.06)
                        .scaleEffect(1 + 0.08 * sin(time * speed * 1.3))
                }
                .overlay {
                    // Borde de luz.
                    Circle()
                        .strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: max(1, size * 0.025)
                        )
                }
                .overlay(alignment: .topLeading) {
                    // Reflejo.
                    Ellipse()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: size * 0.22, height: size * 0.13)
                        .rotationEffect(.degrees(-30))
                        .blur(radius: size * 0.015)
                        .offset(x: size * 0.2, y: size * 0.16)
                }
                .overlay { face(blinking: blinking) }
                .scaleEffect(breath)

            if mood == .sleepy {
                Text(verbatim: "z")
                    .font(.system(size: size * 0.24, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.deep.opacity(0.7))
                    .offset(x: size * 0.42, y: -size * 0.42 - 3 * sin(time * 0.9))
                    .opacity(0.5 + 0.5 * sin(time * 0.9))
            }
        }
        .offset(y: float)
        .shadow(color: Self.deep.opacity(0.35), radius: size * 0.12, y: size * 0.08)
    }

    private func face(blinking: Bool) -> some View {
        let eyeColor = Self.deep
        return VStack(spacing: size * 0.06) {
            HStack(spacing: size * 0.17) {
                eye(blinking: blinking, color: eyeColor)
                eye(blinking: blinking, color: eyeColor)
            }
            mouth(color: eyeColor)
        }
        .overlay {
            if mood == .happy {
                HStack(spacing: size * 0.42) {
                    cheek
                    cheek
                }
                .offset(y: size * 0.05)
            }
        }
        .offset(y: size * 0.04)
    }

    @ViewBuilder
    private func eye(blinking: Bool, color: Color) -> some View {
        switch (mood, blinking) {
        case (.happy, _):
            SmileArc(depth: 1)
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: size * 0.12, height: size * 0.06)
                .rotationEffect(.degrees(180))
        case (_, true), (.sleepy, _):
            Capsule()
                .fill(color)
                .frame(width: size * 0.11, height: size * 0.025)
        default:
            Capsule()
                .fill(color)
                .frame(width: size * 0.09, height: size * 0.14)
                .overlay(alignment: .top) {
                    Circle()
                        .fill(Color.white.opacity(0.9))
                        .frame(width: size * 0.035, height: size * 0.035)
                        .offset(x: size * 0.012, y: size * 0.02)
                }
        }
    }

    @ViewBuilder
    private func mouth(color: Color) -> some View {
        switch mood {
        case .thinking:
            Circle()
                .stroke(color, lineWidth: size * 0.03)
                .frame(width: size * 0.07, height: size * 0.07)
        case .sleepy:
            Capsule()
                .fill(color.opacity(0.8))
                .frame(width: size * 0.08, height: size * 0.02)
        case .calm, .happy:
            SmileArc(depth: mood == .happy ? 1 : 0.6)
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.032, lineCap: .round))
                .frame(width: size * (mood == .happy ? 0.18 : 0.14), height: size * 0.07)
        }
    }

    private var cheek: some View {
        Circle()
            .fill(Color.pink.opacity(0.35))
            .frame(width: size * 0.11, height: size * 0.11)
            .blur(radius: size * 0.015)
    }

    private func orbitingSparks(at time: TimeInterval) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let angle = time * 2.4 + Double(index) * (2 * .pi / 3)
                Circle()
                    .fill(Color.white)
                    .frame(width: size * 0.07, height: size * 0.07)
                    .shadow(color: Self.glow, radius: size * 0.05)
                    .offset(x: cos(angle) * size * 0.62, y: sin(angle) * size * 0.62)
            }
        }
    }

    // MARK: - Colores

    private static let light = Color(red: 0.78, green: 0.98, blue: 0.95)
    private static let glow = Color(red: 0.45, green: 0.92, blue: 0.86)
    private static let deep = Color(red: 0.04, green: 0.30, blue: 0.34)
}

/// Arco de sonrisa; `depth` de 0 (recto) a 1 (curvado).
nonisolated private struct SmileArc: Shape {
    let depth: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 2 * depth)
        )
        return path
    }
}

#Preview("Estados de Choppa") {
    HStack(spacing: 8) {
        LightSpiritView(mood: .calm)
        LightSpiritView(mood: .thinking)
        LightSpiritView(mood: .happy)
        LightSpiritView(mood: .sleepy)
    }
    .padding()
}
