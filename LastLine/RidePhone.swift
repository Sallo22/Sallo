import SwiftUI
import UIKit

@MainActor
final class RidePhoneState: ObservableObject {
    enum App: String, CaseIterable {
        case map = "Карта"
        case speed = "Датчики"
        case radio = "Рейсы"
        case camera = "Фото"

        var icon: String {
            switch self {
            case .map: "map.fill"
            case .speed: "gauge.with.dots.needle.67percent"
            case .radio: "antenna.radiowaves.left.and.right"
            case .camera: "camera.fill"
            }
        }
    }

    struct Service: Identifiable {
        let name: String
        let type: String
        let limit: Int
        let speed: Float
        let location: String
        let detail: String
        let doorsOpen: Bool
        var id: String { name }
    }

    struct Reading {
        var location = Stop.route[0].name
        var distance: Float = 0
        var temperature = -4
        var wind = 0
        var speed: Float = 0
        var clock = "16:40"
        var service: String?
        var trains: [Service] = []
    }

    struct Photo: Identifiable {
        let id = UUID()
        let image: UIImage
        var title: String? = nil
    }

    @Published var app = App.map
    @Published var reading = Reading()
    @Published var wallet = 120
    @Published var items: [PocketItem] = []
    @Published var quick: PocketItem.Tool?
    @Published var equipped: PocketItem.Tool?
    @Published var announcement = ""
    @Published var discoveries: [String] = []
    @Published var photos: [Photo] = []
    @Published var preview: UIImage?
    var select: (PocketItem.Tool) -> Void = { _ in }
    var takePhoto: () -> Void = {}
    var share: (UIImage) -> Void = { _ in }
}

struct RidePhone: View {
    @ObservedObject var state: RidePhoneState
    var packMode = false
    @State private var selectedPhoto: UUID?
    private let accent = Color(red: 0.63, green: 0.89, blue: 0.76)
    private let surface = Color(red: 0.08, green: 0.13, blue: 0.16)

    var body: some View {
        Group {
            if packMode { pack }
            else {
                VStack(spacing: 0) {
                    HStack {
                        Text(state.reading.clock).font(.caption.monospacedDigit().weight(.medium))
                        Spacer()
                        Capsule().fill(.black).frame(width: 50, height: 11)
                        Spacer()
                        Image(systemName: "battery.75percent").font(.caption)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    HStack {
                        Text(state.app.rawValue).font(.title3.bold())
                        Spacer()
                        if state.app == .map { Text("Карта · \(state.wallet) ₽").font(.caption).foregroundStyle(accent) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 9) {
                            switch state.app {
                            case .map: map
                            case .speed: speed
                            case .radio: radio
                            case .camera: camera
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                    }
                    HStack(spacing: 2) {
                        ForEach(RidePhoneState.App.allCases, id: \.self) { item in
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) { state.app = item }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: item.icon).font(.system(size: 15, weight: .semibold))
                                    Text(item.rawValue).font(.caption2.weight(.semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(state.app == item ? accent.opacity(0.13) : .clear,
                                            in: RoundedRectangle(cornerRadius: 9))
                                .foregroundStyle(state.app == item ? accent : .white.opacity(0.72))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(state.app == item ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 8)
                    Capsule().fill(.white.opacity(0.56)).frame(width: 76, height: 3).padding(.vertical, 5)
                }
            }
        }
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [surface, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.22), lineWidth: 3))
        .preferredColorScheme(.dark)
    }

    private var map: some View {
        VStack(alignment: .leading, spacing: 11) {
            Label(state.reading.location, systemImage: "location.fill").font(.subheadline.weight(.semibold))
            GeometryReader { proxy in
                let progress = min(1, max(0, CGFloat(state.reading.distance / 8.12)))
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18)).frame(height: 3)
                    Capsule().fill(accent.opacity(0.65)).frame(width: max(8, proxy.size.width * progress), height: 3)
                    Circle().fill(accent).frame(width: 9, height: 9).offset(x: (proxy.size.width - 9) * progress)
                }
            }
            .frame(height: 10)
            ForEach(Stop.route.indices, id: \.self) { index in
                let stop = Stop.route[index]
                HStack {
                    Image(systemName: index == 0 ? "tree.fill" : "water.waves").foregroundStyle(accent)
                    Text(stop.name)
                    Spacer()
                    Text(String(format: "%.1f км", abs(stop.z) / 1_000)).foregroundStyle(.secondary)
                }
                .font(.subheadline.monospacedDigit())
            }
            if !state.announcement.isEmpty {
                Label(state.announcement, systemImage: "waveform").font(.caption).foregroundStyle(accent)
            }
            ForEach(state.discoveries, id: \.self) { title in
                Label(title, systemImage: "mappin.circle.fill").font(.caption)
            }
        }
    }

    private var speed: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(state.reading.service ?? "Вне поезда").font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(state.reading.speed, format: .number.precision(.fractionLength(1)))
                    .font(.system(size: 46, weight: .semibold, design: .monospaced))
                Text("км/ч").font(.subheadline)
            }
            .foregroundStyle(accent)
            HStack(spacing: 14) {
                Label("\(state.reading.temperature) °C", systemImage: "thermometer.medium")
                Label("\(state.reading.wind) км/ч", systemImage: "wind")
            }
            .font(.caption.monospacedDigit())
        }
    }

    private var radio: some View {
        ForEach(state.reading.trains) { train in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(train.name).bold()
                    Spacer()
                    Text(train.type).foregroundStyle(accent)
                }
                Text(train.doorsOpen ? "\(train.location) · посадка" : train.location).foregroundStyle(.secondary)
                Text(train.detail).foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var camera: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let picture = state.photos.first(where: { $0.id == selectedPhoto })?.image ?? state.preview {
                Image(uiImage: picture).resizable().aspectRatio(contentMode: .fill)
                    .frame(height: 107).frame(maxWidth: .infinity).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }
            if let title = state.photos.first(where: { $0.id == selectedPhoto })?.title ?? state.photos.first?.title {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(accent)
            }
            HStack {
                Button {
                    selectedPhoto = nil
                    state.takePhoto()
                } label: { Label("Снять", systemImage: "camera") }
                .buttonStyle(.borderedProminent).tint(accent).foregroundStyle(.black)
                Spacer()
                if let picture = state.photos.first(where: { $0.id == selectedPhoto })?.image ?? state.photos.first?.image {
                    Button { state.share(picture) } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel("Поделиться снимком")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(state.photos) { photo in
                        Button { selectedPhoto = photo.id } label: {
                            Image(uiImage: photo.image).resizable().aspectRatio(contentMode: .fill)
                                .frame(width: 48, height: 31).clipped()
                                .overlay(.white.opacity(selectedPhoto == photo.id ? 0.5 : 0))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var pack: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Рюкзак", systemImage: "backpack.fill").font(.title3.bold())
            ScrollView {
                ForEach(state.items) { item in
                    HStack(alignment: .center, spacing: 10) {
                        Button { state.select(item.tool) } label: {
                            HStack(alignment: .top) {
                                Image(systemName: item.tool.icon).frame(width: 23).foregroundStyle(accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.tool.name).font(.subheadline.bold())
                                    Text(item.tool.summary).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        Button { state.quick = item.tool } label: {
                            Image(systemName: state.quick == item.tool ? "pin.fill" : "pin")
                                .foregroundStyle(accent)
                                .padding(5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Закрепить \(item.tool.name) в быстром слоте")
                    }
                    .padding(9)
                    .background(.white.opacity(state.equipped == item.tool ? 0.13 : 0.06),
                                in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(15)
    }
}
