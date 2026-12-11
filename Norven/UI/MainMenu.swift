import SwiftUI

struct MainMenu: View {
    @ObservedObject var model: AppModel
    enum Page { case root, new, load, settings }
    @State private var page: Page = .root
    @State private var latest = SaveStore.latest()
    @State private var message = ""

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(uiColor: UIColor(hex: 0x1B2833)), Color(uiColor: UIColor(hex: 0x3A2A20))], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("NORVEN").font(.system(size: 54, weight: .black)).foregroundColor(.white)
                    Text("COMMAND").font(.system(size: 22, weight: .bold)).foregroundColor(Color(uiColor: Faction.norven.accent)).tracking(8)
                    HStack(spacing: 12) {
                        Image(uiImage: FlagArt.image(.norven)).resizable().frame(width: 60, height: 40).cornerRadius(3)
                        Image(uiImage: FlagArt.image(.veltar)).resizable().frame(width: 60, height: 40).cornerRadius(3)
                    }.padding(.top, 8)
                    Text("Вымышленный мир. Все государства, символы и имена придуманы.")
                        .font(.caption).foregroundColor(.white.opacity(0.6)).padding(.top, 6)
                    if !message.isEmpty { Text(message).font(.footnote).foregroundColor(.orange) }
                }.frame(maxWidth: 320, alignment: .leading)
                Group {
                    switch page {
                    case .root: rootButtons
                    case .new: NewCampaign(onStart: { model.start($0) }, onBack: { page = .root })
                    case .load: LoadList(onLoad: { model.start($0) }, onError: { message = $0 }, onBack: { page = .root })
                    case .settings: SettingsPage(onBack: { page = .root })
                    }
                }.frame(width: 340)
            }.padding(24)
        }
        .onAppear { latest = SaveStore.latest() }
    }

    private var rootButtons: some View {
        VStack(spacing: 12) {
            MenuButton(title: "Продолжить", enabled: latest != nil) { if let l = latest { model.start(l.1) } }
            MenuButton(title: "Новая кампания") { page = .new }
            MenuButton(title: "Загрузить") { page = .load }
            MenuButton(title: "Настройки") { page = .settings }
        }
    }
}

struct MenuButton: View {
    let title: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 18, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(Color.white.opacity(enabled ? 0.14 : 0.05)).foregroundColor(.white.opacity(enabled ? 1 : 0.35))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.25), lineWidth: 1))
                .cornerRadius(10)
        }.disabled(!enabled)
    }
}

struct NewCampaign: View {
    let onStart: (CampaignState) -> Void
    let onBack: () -> Void
    @State private var faction: FactionID = .norven
    @State private var difficulty: Difficulty = .medium
    @State private var seedText = String(UInt32.random(in: 1...999_999))

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Новая кампания").font(.title3.bold()).foregroundColor(.white)
            Picker("Сторона", selection: $faction) {
                Text("Норвен").tag(FactionID.norven); Text("Вельтар").tag(FactionID.veltar)
            }.pickerStyle(.segmented)
            Text(Faction.of(faction).economy).font(.caption).foregroundColor(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
            Picker("Сложность", selection: $difficulty) {
                ForEach(Difficulty.allCases, id: \.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            HStack {
                Text("Seed мира").foregroundColor(.white)
                TextField("seed", text: $seedText).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                Button("🎲") { seedText = String(UInt32.random(in: 1...999_999)) }
            }
            MenuButton(title: "Начать") {
                let seed = UInt64(seedText) ?? UInt64(abs(seedText.hashValue))
                let s = CampaignState.new(seed: seed, faction: faction, difficulty: difficulty)
                SaveStore.save(s, slot: "autosave")
                onStart(s)
            }
            MenuButton(title: "Назад", action: onBack)
        }
    }
}

struct LoadList: View {
    let onLoad: (CampaignState) -> Void
    let onError: (String) -> Void
    let onBack: () -> Void
    var body: some View {
        VStack(spacing: 10) {
            Text("Загрузить").font(.title3.bold()).foregroundColor(.white)
            ForEach(SaveStore.slots, id: \.self) { slot in
                let result = SaveStore.load(slot: slot)
                MenuButton(title: label(slot, result), enabled: { if case .success = result { return true }; return false }()) {
                    switch result {
                    case .success(let s): onLoad(s)
                    case .failure(.corrupted): onError("Сохранение повреждено")
                    case .failure(.version): onError("Сохранение из более новой версии")
                    case .failure(.missing): break
                    }
                }
            }
            MenuButton(title: "Назад", action: onBack)
        }
    }

    private func label(_ slot: String, _ r: Result<CampaignState, SaveStore.LoadError>) -> String {
        let name: String = slot == "autosave" ? "Автосохранение" : "Слот \(slot.dropFirst(4))"
        switch r {
        case .success(let s): return "\(name): \(Faction.of(s.faction).name), день \(s.day)"
        case .failure(.missing): return "\(name): пусто"
        case .failure(.corrupted): return "\(name): повреждено"
        case .failure(.version): return "\(name): новая версия"
        }
    }
}

struct SettingsPage: View {
    let onBack: () -> Void
    @State private var settings = Settings.current
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Настройки").font(.title3.bold()).foregroundColor(.white)
            Picker("Качество", selection: $settings.quality) {
                Text("Низкое").tag(0); Text("Среднее").tag(1); Text("Высокое").tag(2)
            }.pickerStyle(.segmented)
            Toggle("Режим 60 к/с", isOn: $settings.fps60).foregroundColor(.white)
            Toggle("Инверсия по вертикали", isOn: $settings.invertY).foregroundColor(.white)
            Text("Чувствительность: \(String(format: "%.1f", settings.lookSensitivity))").foregroundColor(.white)
            Slider(value: $settings.lookSensitivity, in: 0.3...2.5)
            MenuButton(title: "Сохранить и назад") { Settings.current = settings; onBack() }
        }
    }
}
