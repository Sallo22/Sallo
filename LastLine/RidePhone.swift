import SwiftUI

final class RidePhoneState: ObservableObject {
    struct Service: Identifiable {
        let name: String
        let limit: Int
        let speed: Float
        let location: String
        let doorsOpen: Bool
        var id: String { name }
    }

    struct Reading {
        var location = Stop.route[0].name
        var distance: Float = 0
        var temperature = -4
        var wind = 0
        var speed: Float = 0
        var onBoard = false
        var service: String?
        var trains: [Service] = []
    }

    @Published var reading = Reading()
    @Published var flashlight = false
    @Published var binoculars = false
}

struct RidePhone: View {
    private enum App: String, CaseIterable {
        case map = "Карта"
        case speed = "Скорость"
        case radio = "Рация"
        case bag = "Рюкзак"

        var icon: String {
            switch self {
            case .map: "map"
            case .speed: "speedometer"
            case .radio: "antenna.radiowaves.left.and.right"
            case .bag: "backpack"
            }
        }
    }

    @ObservedObject var state: RidePhoneState
    @State private var app = App.map
    private let accent = Color(red: 0.55, green: 0.83, blue: 0.90)
    private let paper = Color(red: 0.075, green: 0.12, blue: 0.16)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(app.rawValue).font(.title3.bold())
                Spacer()
                Text("\(state.reading.temperature) °C").font(.footnote.monospacedDigit()).foregroundStyle(accent)
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 11)
            Divider().overlay(.white.opacity(0.13))
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    switch app {
                    case .map: map
                    case .speed: speed
                    case .radio: radio
                    case .bag: bag
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(15)
            }
            Divider().overlay(.white.opacity(0.13))
            HStack(spacing: 0) {
                ForEach(App.allCases, id: \.self) { item in
                    Button { app = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 17, weight: .semibold))
                            Text(item.rawValue).font(.caption2.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(app == item ? accent : .white.opacity(0.72))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(app == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 6)
        }
        .foregroundStyle(.white)
        .background(paper)
        .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .preferredColorScheme(.dark)
    }

    private var map: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(state.reading.location, systemImage: "location.fill").font(.subheadline.weight(.semibold))
            ProgressView(value: min(Double(state.reading.distance), 8.12), total: 8.12).tint(accent)
            ForEach(Stop.route.indices, id: \.self) { index in
                let stop = Stop.route[index]
                HStack {
                    Circle().fill(stop.name == state.reading.location ? accent : .white.opacity(0.30))
                        .frame(width: 8, height: 8)
                    Text(stop.name)
                    Spacer()
                    Text(String(format: "%.1f км", abs(stop.z) / 1_000)).foregroundStyle(.secondary)
                }
                .font(.subheadline.monospacedDigit())
            }
        }
    }

    private var speed: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.reading.service ?? "Вне поезда").font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(state.reading.speed, format: .number.precision(.fractionLength(1)))
                    .font(.system(size: 44, weight: .semibold, design: .monospaced))
                Text("км/ч").font(.subheadline)
            }
            .foregroundStyle(accent)
            Label("Ветер \(state.reading.wind) км/ч", systemImage: "wind")
        }
    }

    private var radio: some View {
        ForEach(state.reading.trains) { train in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(train.name).bold()
                    Spacer()
                    Text(String(format: "%.1f км/ч", train.speed)).foregroundStyle(accent)
                }
                Text(train.doorsOpen ? "\(train.location) · посадка" : train.location).foregroundStyle(.secondary)
                Text("Предел состава \(train.limit) км/ч").font(.caption).foregroundStyle(.secondary)
            }
            .font(.subheadline.monospacedDigit())
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
        }
    }

    private var bag: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $state.flashlight) { Label("Фонарь", systemImage: "flashlight.on.fill") }
            Toggle(isOn: $state.binoculars) { Label("Бинокль", systemImage: "binoculars.fill") }
            HStack {
                Label("Термометр", systemImage: "thermometer.medium")
                Spacer()
                Text("\(state.reading.temperature) °C").foregroundStyle(accent)
            }
        }
        .font(.subheadline)
        .tint(accent)
    }
}
