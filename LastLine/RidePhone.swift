import SwiftUI
import UIKit

@MainActor
final class RidePhoneState: ObservableObject {
    enum App: String, CaseIterable {
        case map = "Карта"
        case speed = "Датчики"
        case radio = "Рейсы"
        case camera = "Камера"
        case wallet = "Проезд"

        var icon: String {
            switch self {
            case .map: "map.fill"
            case .speed: "gauge.with.dots.needle.67percent"
            case .radio: "antenna.radiowaves.left.and.right"
            case .camera: "camera"
            case .wallet: "creditcard"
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

    @Published var app: App?
    @Published var reading = Reading()
    @Published var wallet = 120
    @Published var items: [PocketItem] = []
    @Published var quick: PocketItem.Tool?
    @Published var equipped: PocketItem.Tool?
    @Published var announcement = ""
    @Published var discoveries: [String] = []
    @Published var photos: [Photo] = []
    @Published var preview: UIImage?
    @Published var ticket = "Следующая оплата у турникета"
    @Published var cartridges = 0
    @Published var quality = SceneQuality.automatic
    @Published var volume = 0.8
    @Published var sensitivity = 1.0
    var select: (PocketItem.Tool) -> Void = { _ in }
    var takePhoto: () -> Void = {}
    var share: (UIImage) -> Void = { _ in }
    var close: () -> Void = {}
    var restart: () -> Void = {}
    var changeQuality: (SceneQuality) -> Void = { _ in }
    var changeVolume: (Double) -> Void = { _ in }
    var changeSensitivity: (Double) -> Void = { _ in }
}

enum RidePanelKind { case phone, bag, settings }

private let panelPaper = Color(red: 0.94, green: 0.93, blue: 0.89)
private let panelInk = Color(red: 0.13, green: 0.15, blue: 0.15)
private let panelMuted = Color(red: 0.32, green: 0.34, blue: 0.32)
private let panelRule = Color(red: 0.78, green: 0.78, blue: 0.73)
private let panelAccent = Color(red: 0.50, green: 0.23, blue: 0.14)

struct RidePanel: View {
    @ObservedObject var state: RidePhoneState
    let kind: RidePanelKind
    let version: String

    var body: some View {
        Group {
            switch kind {
            case .phone: RidePhone(state: state)
            case .bag: RideBag(state: state)
            case .settings: RideSettings(state: state, version: version)
            }
        }
        .foregroundStyle(panelInk)
        .background(panelPaper)
        .preferredColorScheme(.light)
        .environment(\.colorScheme, .light)
        .tint(panelAccent)
    }
}

private struct RidePhone: View {
    @ObservedObject var state: RidePhoneState
    @State private var selectedPhoto: UUID?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(state.reading.clock).font(.system(.caption, design: .monospaced).weight(.medium))
                Spacer()
                Image(systemName: "antenna.radiowaves.left.and.right")
                Image(systemName: "battery.75percent")
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(panelPaper)
            .background(panelInk)

            HStack(spacing: 6) {
                if state.app != nil {
                    Button { state.app = nil } label: {
                        Image(systemName: "chevron.left").frame(width: 38, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Домой")
                }
                Text(state.app?.rawValue ?? "Телефон").font(.headline)
                Spacer()
                closePanel(state.close)
            }
            .padding(.leading, state.app == nil ? 12 : 0)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch state.app {
                    case .none: home
                    case .map: map
                    case .speed: speed
                    case .radio: radio
                    case .camera: camera
                    case .wallet: wallet
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
        }
        .background(panelPaper)
        .padding(4)
        .background(panelInk)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.reading.location).font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 6) {
                ForEach(RidePhoneState.App.allCases, id: \.self) { app in
                    Button { state.app = app } label: {
                        VStack(spacing: 4) {
                            Image(systemName: app.icon)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(panelAccent)
                            Text(app.rawValue).font(.caption.weight(.medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 53)
                        .background(panelRule.opacity(0.35), in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !state.announcement.isEmpty {
                Divider()
                Text(state.announcement).font(.caption).foregroundStyle(panelMuted)
            }
        }
    }

    private var map: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(state.reading.location, systemImage: "location").font(.subheadline.bold())
            GeometryReader { proxy in
                let progress = min(1, max(0, CGFloat(state.reading.distance / 8.12)))
                ZStack(alignment: .leading) {
                    Rectangle().fill(panelRule).frame(height: 2)
                    Circle().fill(panelAccent).frame(width: 8, height: 8).offset(x: (proxy.size.width - 8) * progress)
                }
            }
            .frame(height: 9)
            ForEach(Stop.route.indices, id: \.self) { index in
                let stop = Stop.route[index]
                HStack {
                    Text(stop.name)
                    Spacer()
                    Text(abs(stop.z) / 1_000, format: .number.precision(.fractionLength(1)))
                        .monospacedDigit()
                }
                .font(.caption)
            }
            ForEach(state.discoveries, id: \.self) { title in
                Label(title, systemImage: "mappin").font(.caption).foregroundStyle(panelAccent)
            }
        }
    }

    private var speed: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.reading.service ?? "Вне поезда").font(.caption).foregroundStyle(panelMuted)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(state.reading.speed, format: .number.precision(.fractionLength(1)))
                    .font(.system(size: 42, weight: .semibold, design: .monospaced))
                Text("км/ч").font(.subheadline)
            }
            Divider()
            HStack(spacing: 12) {
                Label("\(state.reading.temperature) °C", systemImage: "thermometer.medium")
                Label("\(state.reading.wind) км/ч", systemImage: "wind")
            }
            .font(.caption)
        }
    }

    private var radio: some View {
        ForEach(state.reading.trains) { train in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(train.name).bold()
                    Spacer()
                    Text(train.type).foregroundStyle(panelAccent)
                }
                Text(train.doorsOpen ? "\(train.location) · посадка" : train.location)
                    .foregroundStyle(panelMuted)
                Text(train.detail).foregroundStyle(panelMuted)
            }
            .font(.caption)
            Divider()
        }
    }

    private var wallet: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Транспортная карта").font(.caption).foregroundStyle(panelMuted)
            Text("\(state.wallet) ₽").font(.system(size: 32, weight: .semibold, design: .monospaced))
            Divider()
            Text(state.ticket).font(.subheadline.weight(.medium))
            ForEach(Stop.route.indices, id: \.self) { index in
                HStack {
                    Text(Stop.route[index].name)
                    Spacer()
                    Text("\(index == 0 ? 32 : 38) ₽").monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(panelMuted)
            }
        }
    }

    private var camera: some View {
        let photo = state.photos.first(where: { $0.id == selectedPhoto })
        return VStack(alignment: .leading, spacing: 5) {
            if let picture = photo?.image ?? state.preview {
                GeometryReader { proxy in
                    Image(uiImage: picture).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                }
                .frame(height: 76)
            }
            HStack {
                Button {
                    selectedPhoto = nil
                    state.takePhoto()
                } label: { Label("Снять", systemImage: "camera") }
                .buttonStyle(.borderedProminent)
                Spacer()
                if let picture = photo?.image ?? state.photos.first?.image {
                    Button { state.share(picture) } label: { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 36) }
                        .accessibilityLabel("Поделиться снимком")
                }
            }
            if !state.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(state.photos) { photo in
                            Button { selectedPhoto = photo.id } label: {
                                Image(uiImage: photo.image).resizable().aspectRatio(contentMode: .fill)
                                    .frame(width: 44, height: 29).clipped()
                                    .overlay(Rectangle().strokeBorder(selectedPhoto == photo.id ? panelAccent : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(photo.title ?? "Снимок")
                        }
                    }
                }
            }
        }
    }
}

private struct RideBag: View {
    @ObservedObject var state: RidePhoneState
    @State private var selection: PocketItem.Tool?

    private var tool: PocketItem.Tool? {
        selection.flatMap { choice in state.items.contains { $0.tool == choice } ? choice : nil }
            ?? state.equipped ?? state.items.first?.tool
    }

    var body: some View {
        VStack(spacing: 0) {
            panelTitle("Рюкзак", close: state.close)
            HStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(state.items) { item in
                            Button { selection = item.tool } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: item.tool.icon).frame(width: 18)
                                    Text(item.tool.name).lineLimit(1)
                                    Spacer(minLength: 0)
                                    if state.quick == item.tool { Image(systemName: "pin.fill").font(.caption2) }
                                }
                                .font(.subheadline)
                                .frame(height: 43)
                                .padding(.horizontal, 8)
                                .foregroundStyle(tool == item.tool ? panelAccent : panelInk)
                                .background(tool == item.tool ? panelRule.opacity(0.52) : .clear)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(tool == item.tool ? .isSelected : [])
                        }
                    }
                }
                .frame(width: 142)
                Divider()
                ScrollView {
                    if let tool {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: tool.icon).font(.title2).foregroundStyle(panelAccent)
                            Text(tool.name).font(.headline)
                            Text(tool.summary).font(.caption).foregroundStyle(panelMuted)
                            if tool == .signal { Text("Заряды: \(state.cartridges)").font(.caption.monospacedDigit()) }
                            if tool != .keepsake {
                                Button(actionTitle(tool)) {
                                    state.select(tool)
                                }
                                .buttonStyle(.borderedProminent)
                                Button(state.quick == tool ? "Убрать из быстрого слота" : "В быстрый слот") {
                                    state.quick = state.quick == tool ? nil : tool
                                }
                                .font(.caption.weight(.medium))
                                .padding(.vertical, 5)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    }
                }
            }
        }
    }

    private func actionTitle(_ tool: PocketItem.Tool) -> String {
        if tool == .tea || tool == .warmer { return "Использовать" }
        return state.equipped == tool ? "Убрать" : "Взять"
    }
}

private struct RideSettings: View {
    @ObservedObject var state: RidePhoneState
    let version: String
    @State private var confirmRestart = false

    var body: some View {
        VStack(spacing: 0) {
            panelTitle("Настройки", close: state.close)
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Графика").font(.subheadline.bold())
                    Picker("Графика", selection: $state.quality) {
                        ForEach(SceneQuality.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(graphicsHint).font(.caption).foregroundStyle(panelMuted)
                    Divider()
                    Text("Громкость").font(.subheadline.bold())
                    Slider(value: $state.volume, in: 0...1).accessibilityLabel("Громкость")
                    Text("Чувствительность обзора").font(.subheadline.bold())
                    Slider(value: $state.sensitivity, in: 0.55...1.65).accessibilityLabel("Чувствительность обзора")
                    Divider()
                    HStack {
                        Button("Начать заново") { confirmRestart = true }
                        Spacer()
                        Text(version).font(.caption).foregroundStyle(panelMuted)
                    }
                }
                .padding(12)
            }
        }
        .onChange(of: state.quality, perform: state.changeQuality)
        .onChange(of: state.volume, perform: state.changeVolume)
        .onChange(of: state.sensitivity, perform: state.changeSensitivity)
        .alert("Начать заново?", isPresented: $confirmRestart) {
            Button("Отмена", role: .cancel) {}
            Button("Начать", role: .destructive, action: state.restart)
        } message: { Text("Текущая поездка и предметы будут сброшены.") }
    }

    private var graphicsHint: String {
        switch state.quality {
        case .automatic: "Разрешение меняется по нагрузке. Цель — 60 кадров/с."
        case .fast: "Меньше снега и дальних деталей. Цель — 60 кадров/с."
        case .detailed: "Тени и дальние детали. Цель — 30 кадров/с."
        }
    }
}

private func panelTitle(_ title: String, close: @escaping () -> Void) -> some View {
    VStack(spacing: 0) {
        HStack {
            Text(title).font(.headline)
            Spacer()
            closePanel(close)
        }
        .padding(.leading, 14)
        Divider()
    }
}

private func closePanel(_ close: @escaping () -> Void) -> some View {
    Button(action: close) {
        Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
            .frame(width: 44, height: 44)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Закрыть")
}
