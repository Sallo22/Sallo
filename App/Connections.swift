import SwiftUI

@MainActor struct Connections: View {
    @ObservedObject var configuration: Configuration
    @ObservedObject var telegram: Telegram
    @ObservedObject var qwen: LocalQwen
    @Environment(\.dismiss) private var dismiss
    @State private var authentication = ""
    @State private var working = false
    @State private var recovery = false
    @State private var recoveryNote = ""

    private var phase: (String, Bool)? {
        switch telegram.state {
        case "authorizationStateWaitPhoneNumber": return ("Телефон в международном формате", false)
        case "authorizationStateWaitCode": return ("Код Telegram", true)
        case "authorizationStateWaitPassword": return ("Пароль Telegram", true)
        case "authorizationStateWaitEmailAddress": return ("Адрес почты для Telegram", false)
        case "authorizationStateWaitEmailCode": return ("Код из письма Telegram", true)
        default: return nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Локальная модель") {
                    if qwen.available {
                        Label("Qwen3‑1.7B подключена", systemImage: "checkmark.circle").foregroundStyle(Palette.accent)
                        Text("Запросы обрабатываются на iPhone. Поиск предложений требует подключения доставки.")
                            .font(.footnote).foregroundStyle(Palette.secondary)
                    } else {
                        if qwen.downloading {
                            ProgressView(qwen.verifying ? "Проверка файла" : "Загрузка модели")
                        } else {
                            Button("Скачать модель") { Task { await qwen.download() } }
                        }
                        Text("Qwen3‑1.7B · около 1,3 ГБ").font(.footnote).foregroundStyle(Palette.secondary)
                    }
                    if let issue = qwen.issue { Text(issue).font(.footnote).foregroundStyle(.orange) }
                }

                Section {
                    SecureField("Ключ OpenAI", text: $configuration.modelKey)
                    TextField("Модель", text: $configuration.modelName)
                    SecureField("Ключ Brave Search", text: $configuration.searchKey)
                } header: { Text("Модель и веб-поиск") }
                footer: { Text("OpenAI разбирает свободные команды, если локальная модель ещё не выбрана. Поисковые запросы получает Brave.") }

                Section("Telegram") {
                    TextField("API ID", text: $configuration.telegramID).keyboardType(.numberPad)
                    SecureField("API Hash", text: $configuration.telegramHash)
                    if telegram.state == "authorizationStateReady" {
                        Label("Аккаунт подключён", systemImage: "checkmark.circle").foregroundStyle(Palette.accent)
                        Button("Закрыть вопрос об отправке") { recovery = true }
                        if !recoveryNote.isEmpty { Text(recoveryNote).font(.footnote) }
                    } else if let phase {
                        Group {
                            if phase.1 { SecureField(phase.0, text: $authentication).textContentType(telegram.state.contains("Code") ? .oneTimeCode : .password) }
                            else { TextField(phase.0, text: $authentication).keyboardType(telegram.state.contains("Phone") ? .phonePad : .emailAddress) }
                        }
                        Button("Продолжить вход") {
                            working = true
                            let value = authentication
                            authentication = ""
                            Task { await telegram.authenticate(value); working = false }
                        }.disabled(working || authentication.isEmpty)
                    } else if telegram.state == "unconfigured" || telegram.state == "authorizationStateWaitTdlibParameters" {
                        Button("Подключить Telegram") { if configuration.save() { telegram.start() } }
                    } else if telegram.state == "starting" {
                        ProgressView()
                    } else {
                        Text("Заверши этот этап входа в официальном приложении Telegram.")
                    }
                    if !telegram.issue.isEmpty { Text(telegram.issue).font(.footnote).foregroundStyle(.orange) }
                }

                Section {
                    Picker("Режим", selection: $configuration.pizzaMode) {
                        Text("Сайт вручную").tag("disabled")
                        Text("Тест без оплаты").tag("test")
                        Text("Сервис партнёра").tag("partner")
                    }
                    if configuration.pizzaMode == "partner" {
                        TextField("HTTPS-адрес API партнёра", text: $configuration.pizzaGateway)
                        SecureField("Токен партнёра", text: $configuration.pizzaToken)
                        TextField("HTTPS-источник оплаты", text: $configuration.pizzaPaymentOrigin)
                    } else if configuration.pizzaMode == "test" {
                        Toggle("Изменить цену перед оплатой", isOn: $configuration.pizzaPriceChange)
                        Toggle("Оборвать связь после оплаты", isOn: $configuration.pizzaDisconnect)
                    }
                } header: { Text("Доставка") }
                footer: { Text("Тестовые цены и заказы остаются на устройстве. Для реального заказа нужен подключённый партнёр.") }

                Section("Часы работы заведений") {
                    SecureField("Ключ Google Places API", text: $configuration.placesKey)
                }

                Section("Источник файлов") {
                    SecureField("HTTPS-страница сервиса", text: $configuration.sitePage)
                    SecureField("HTTPS-адрес API статуса", text: $configuration.statusEndpoint)
                }

                Section {
                    SecureField("Токен Gmail с доступом на чтение", text: $configuration.gmailToken)
                    TextField("Отправитель писем с кодом", text: $configuration.mailSender).keyboardType(.emailAddress)
                    TextField("CSS-селектор поля кода", text: $configuration.otpField)
                } header: { Text("Вход на сайт по письму") }
                footer: { Text("Сайт должен добавлять идентификатор запроса в тему письма. Код заполняется в браузере после твоей команды.") }

                if !configuration.error.isEmpty { Text(configuration.error).foregroundStyle(.orange) }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .scrollContentBackground(.hidden)
            .background(Palette.base)
            .navigationTitle("Подключения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { if configuration.save() { telegram.start(); dismiss() } }.fontWeight(.semibold)
                }
            }
            .confirmationDialog("Ты проверил переписку в Telegram?", isPresented: $recovery, titleVisibility: .visible) {
                Button("Да, закрыть вопрос") {
                    Task {
                        do {
                            try await telegram.dismissPending()
                            recoveryNote = "Журнал больше не ждёт подтверждения этой отправки."
                        } catch { recoveryNote = error.localizedDescription }
                    }
                }
            } message: {
                Text("Если статус остался неизвестен, сначала открой соответствующий чат в Telegram и проверь, появилось ли там сообщение.")
            }
        }
    }
}
