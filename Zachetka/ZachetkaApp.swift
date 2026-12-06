import SwiftUI
import UniformTypeIdentifiers

struct Subject: Codable, Identifiable { let id: String; let semester: Int; let code: String; let title: String; let assessments: [String]; let kind: String }
struct Option: Codable, Identifiable { let id: String; var text: String; var is_correct: Bool }
struct Question: Codable, Identifiable { let id: String; let subject_id: String; var text: String; var options: [Option]; var explanation: String }
struct Seed: Codable { let subjects: [Subject]; let questions: [Question] }
struct Attempt: Codable, Identifiable { var id = UUID(); let subject: String; let date: Date; let correct: Int; let total: Int }
struct Session: Codable, Identifiable { var id = UUID(); let subject: String; let ids: [String]; let mode: String; var index = 0; var answers: [String:String] = [:] }
struct Profile: Codable { var name = ""; var group = ""; var email = ""; var phone = ""; var birthday = Date(); var submitted: Date?; var subscription: Date?; var documents: [String:String] = [:] }
final class Store: ObservableObject {
    @Published var subjects: [Subject] = []
    @Published var questions: [Question] = []
    @Published var attempts: [Attempt] = []
    @Published var mistakes: Set<String> = []
    @Published var learned: Set<String> = []
    @Published var session: Session?
    @Published var profile = Profile()
    @Published var error: String?
    private let defaults = UserDefaults.standard
    init() { load() }
    func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? { guard let data = defaults.data(forKey: key) else { return nil }; return try? JSONDecoder().decode(type, from: data) }
    func write<T: Encodable>(_ value: T, _ key: String) { do { defaults.set(try JSONEncoder().encode(value), forKey: key) } catch { self.error = error.localizedDescription } }
    func load() { do { guard let url = Bundle.main.url(forResource: "zachetka_seed", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }; let seed = try JSONDecoder().decode(Seed.self, from: Data(contentsOf: url)); subjects = seed.subjects; questions = read([Question].self,"questions") ?? seed.questions; attempts = read([Attempt].self,"attempts") ?? []; mistakes = read(Set<String>.self,"mistakes") ?? []; learned = read(Set<String>.self,"learned") ?? []; session = read(Session.self,"session"); profile = read(Profile.self,"profile") ?? Profile(); error = nil } catch { self.error = error.localizedDescription } }
    func save() { write(questions,"questions"); write(attempts,"attempts"); write(mistakes,"mistakes"); write(learned,"learned"); write(session,"session"); write(profile,"profile") }
    func items(_ subject: String) -> [Question] { questions.filter { $0.subject_id == subject } }
    func start(_ subject: Subject, mode: String) { let pool = items(subject.id).filter { mode != "Работа над ошибками" || mistakes.contains($0.id) }; guard !pool.isEmpty else { return }; session = Session(subject: subject.id, ids: pool.shuffled().map(\.id), mode: mode); save() }
    func finish(_ s: Session) -> Attempt { var score = 0; for q in questions where s.ids.contains(q.id) { if q.options.contains(where: { $0.id == s.answers[q.id] && $0.is_correct }) { score += 1; mistakes.remove(q.id); learned.insert(q.id) } else { mistakes.insert(q.id); learned.remove(q.id) } }; let a = Attempt(subject: s.subject, date: Date(), correct: score, total: s.ids.count); attempts.insert(a, at: 0); session = nil; save(); return a }
}
@main struct ZachetkaApp: App { @StateObject private var store = Store(); var body: some Scene { WindowGroup { EntryView().environmentObject(store) } } }
struct RootView: View {
    @EnvironmentObject var store: Store
    var body: some View { TabView { NavigationStack { HomeView() }.tabItem { Label("Предметы", systemImage: "books.vertical") }; NavigationStack { StatsView() }.tabItem { Label("Ведомость", systemImage: "chart.bar.xaxis") }; NavigationStack { ProfileView() }.tabItem { Label("Профиль", systemImage: "person.crop.circle") } }.tint(.blue).alert("Ошибка", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("OK") { store.error = nil } } message: { Text(store.error ?? "") } }
}
struct HomeView: View {
    @EnvironmentObject var store: Store
    @State private var search = ""
    @State private var resume = false
    var body: some View { List {
        Section { VStack(alignment: .leading, spacing: 12) { Label("Подготовка к сессии", systemImage: "graduationcap.fill").font(.title2.bold()); Text("\(store.learned.count) из \(store.questions.count) вопросов освоено").font(.subheadline); ProgressView(value: Double(store.learned.count), total: Double(max(1,store.questions.count))).tint(.white) }.foregroundStyle(.white).padding().frame(maxWidth: .infinity, alignment: .leading).background(.blue.gradient, in: RoundedRectangle(cornerRadius: 18)).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            if store.session != nil { Button("Продолжить начатый тест") { resume = true } }
        }
        ForEach(1...8, id: \.self) { sem in let items = store.subjects.filter { $0.semester == sem && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)) }; if !items.isEmpty { Section("\(sem) семестр") { ForEach(items) { subject in NavigationLink { SubjectView(subject: subject) } label: { VStack(alignment: .leading, spacing: 5) { Text(subject.title).font(.headline); Text(subject.assessments.joined(separator: ", ") + " · \(store.items(subject.id).count) вопросов").font(.caption).foregroundStyle(.secondary) } } } } } }
        Section { Text("Тренировочные вопросы версии 0.3. Не официальные экзаменационные билеты; требуют проверки по материалам преподавателя.").font(.footnote).foregroundStyle(.secondary) }
    }.navigationTitle("Зачётка").searchable(text: $search, prompt: "Поиск дисциплины").navigationDestination(isPresented: $resume) { QuizView() } }
}
struct SubjectView: View {
    let subject: Subject
    @EnvironmentObject var store: Store
    @State private var launch = false
    @State private var pendingMode: String? = nil
    var body: some View { List { Section { Text(subject.title).font(.title2.bold()); Text(subject.assessments.joined(separator: ", ")).foregroundStyle(.secondary); Text("\(store.items(subject.id).count) вопросов") }; Section("Режимы") { mode("Подготовка", "Ответ и пояснение сразу", "book"); mode("Экзамен", "Результат после всех вопросов", "checkmark.seal"); mode("Работа над ошибками", "Только вопросы с ошибками", "arrow.clockwise").disabled(!store.items(subject.id).contains { store.mistakes.contains($0.id) }) }; Section { NavigationLink("Редактор вопросов") { QuestionList(subject: subject) } }; if let a = store.attempts.first(where: { $0.subject == subject.id }) { Section("Последняя проверка") { Text("\(a.correct) / \(a.total) правильных ответов") } } }.navigationTitle("Дисциплина").navigationBarTitleDisplayMode(.inline).navigationDestination(isPresented: $launch) { QuizView() }.confirmationDialog("Есть незавершённый тест", isPresented: Binding(get: { pendingMode != nil }, set: { if !$0 { pendingMode = nil } }), titleVisibility: .visible) { Button("Продолжить начатый") { pendingMode = nil; launch = true }; Button("Начать заново", role: .destructive) { if let m = pendingMode { store.start(subject, mode: m); launch = true }; pendingMode = nil }; Button("Отмена", role: .cancel) { pendingMode = nil } } }
    func mode(_ title: String, _ detail: String, _ icon: String) -> some View { Button { if store.session != nil { pendingMode = title } else { store.start(subject, mode: title); launch = true } } label: { Label { VStack(alignment: .leading) { Text(title).font(.headline); Text(detail).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: icon) } } }
}
struct QuizView: View {
    @EnvironmentObject var store: Store
    @State private var result: Attempt?
    @State private var completed: Session?
    var body: some View { Group { if let a = result, let s = completed { resultView(a,s) } else if let s = store.session, s.ids.indices.contains(s.index), let q = store.questions.first(where: { $0.id == s.ids[s.index] }) { ScrollView { VStack(alignment: .leading, spacing: 18) { Text("Вопрос \(s.index + 1) из \(s.ids.count)").font(.subheadline).foregroundStyle(.secondary); ProgressView(value: Double(s.answers.count), total: Double(s.ids.count)); Text(q.text).font(.title2.bold()); ForEach(q.options) { o in Button { if s.mode == "Экзамен" || s.answers[q.id] == nil { store.session?.answers[q.id] = o.id; store.save() } } label: { HStack { Text(o.text).frame(maxWidth: .infinity, alignment: .leading); if s.answers[q.id] == o.id { Image(systemName: "checkmark.circle.fill") } }.padding().background(color(o,q,s).opacity(0.15), in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(color(o,q,s)) }.buttonStyle(.plain) }; if s.mode != "Экзамен", let answer = s.answers[q.id] { VStack(alignment: .leading) { Text(q.options.contains { $0.id == answer && $0.is_correct } ? "Верно!" : "Неверно").font(.headline); Text(q.explanation) }.padding().frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12)) }; HStack { Button("Назад") { store.session?.index -= 1; store.save() }.disabled(s.index == 0); Spacer(); Button(s.index == s.ids.count - 1 ? "Получить результат" : "Далее") { if s.index == s.ids.count - 1 { completed = s; result = store.finish(s) } else { store.session?.index += 1; store.save() } }.buttonStyle(.borderedProminent).disabled(s.answers[q.id] == nil || (s.index == s.ids.count - 1 && s.answers.count != s.ids.count)) } }.padding() } } else { Text("Нет активного теста") } }.navigationTitle("Тестирование").navigationBarTitleDisplayMode(.inline) }
    func color(_ o: Option,_ q: Question,_ s: Session) -> Color { if s.mode != "Экзамен", s.answers[q.id] != nil { if o.is_correct { return .green }; if s.answers[q.id] == o.id { return .red } }; return s.answers[q.id] == o.id ? .blue : .primary }
    func resultView(_ a: Attempt,_ s: Session) -> some View { List { Section { VStack(spacing: 10) { Image(systemName: "checkmark.seal.fill").font(.system(size: 48)).foregroundStyle(.blue); Text("\(a.correct) / \(a.total)").font(.largeTitle.bold()); Text(Double(a.correct)/Double(max(1,a.total)) >= 0.7 ? "Зачтено" : "Не зачтено"); Text("Порог: 70%") }.frame(maxWidth: .infinity) }; Section("Разбор ответов") { ForEach(s.ids, id: \.self) { id in if let q = store.questions.first(where: { $0.id == id }) { VStack(alignment: .leading, spacing: 6) { Text(q.text).font(.headline); Text("Ваш ответ: " + (q.options.first { $0.id == s.answers[id] }?.text ?? "—")); Text("Правильный ответ: " + (q.options.first { $0.is_correct }?.text ?? "—")).foregroundStyle(.green); Text(q.explanation).font(.caption).foregroundStyle(.secondary) } } } } } }
}
struct StatsView: View { @EnvironmentObject var store: Store; var body: some View { List { Section("Общий прогресс") { LabeledContent("Освоено", value: "\(store.learned.count) / \(store.questions.count)"); LabeledContent("Ошибок для повторения", value: "\(store.mistakes.count)"); LabeledContent("Тестов завершено", value: "\(store.attempts.count)") }; Section("История") { if store.attempts.isEmpty { Text("Пока нет результатов") }; ForEach(store.attempts) { a in VStack(alignment: .leading) { Text(store.subjects.first { $0.id == a.subject }?.title ?? a.subject).font(.headline); Text("\(a.correct) / \(a.total) · " + a.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary) } } } }.navigationTitle("Ведомость") } }
struct QuestionList: View { let subject: Subject; @EnvironmentObject var store: Store; var body: some View { List { NavigationLink("Добавить вопрос") { Editor(question: Question(id: UUID().uuidString, subject_id: subject.id, text: "", options: (0..<4).map { Option(id: UUID().uuidString, text: "", is_correct: $0 == 0) }, explanation: "")) }; ForEach(store.items(subject.id)) { q in NavigationLink(q.text) { Editor(question: q) } } }.navigationTitle("Редактор вопросов") } }
struct Editor: View { @EnvironmentObject var store: Store; @Environment(\.dismiss) var dismiss; @State var question: Question; var body: some View { Form { Section("Вопрос") { TextField("Текст вопроса", text: $question.text, axis: .vertical) }; Section("Варианты ответа") { ForEach(question.options.indices, id: \.self) { i in TextField("Вариант \(i+1)", text: $question.options[i].text) }; Picker("Правильный вариант", selection: Binding(get: { question.options.firstIndex { $0.is_correct } ?? 0 }, set: { index in for i in question.options.indices { question.options[i].is_correct = i == index } })) { ForEach(0..<4) { Text("Вариант \($0+1)").tag($0) } } }; Section("Пояснение") { TextField("Пояснение", text: $question.explanation, axis: .vertical) }; Button("Сохранить вопрос") { if let i = store.questions.firstIndex(where: { $0.id == question.id }) { store.questions[i] = question } else { store.questions.append(question) }; store.save(); dismiss() }.disabled(([question.text,question.explanation] + question.options.map(\.text)).contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) }.navigationTitle("Редактор вопроса") } }
struct ProfileView: View {
    @EnvironmentObject var store: Store
    var body: some View { List { Section { Text(store.profile.name.isEmpty ? "Студент Обыкновенный" : store.profile.name).font(.title2.bold()); Text(store.profile.group.isEmpty ? "Группа не указана" : store.profile.group); NavigationLink("Настройки профиля") { RegistrationView() } }; Section("Допуск к сессии") { Text(store.profile.submitted == nil ? "Заявление не подано" : "Заявление находится на согласовании"); if let d = store.profile.submitted { Text("День \(min(120, max(1, (Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0) + 1))) из 120").foregroundStyle(.secondary) }; NavigationLink("Заявление на доступ к заданиям") { RegistrationView() } }; Section("Подписка") { NavigationLink("Оформление подписки") { SubscriptionView() } }; Section("О приложении") { Text("Учебная демонстрация. Согласования и подписка имитируются локально. Реальные документы, платежи и серверная авторизация не требуются.").font(.footnote) } }.navigationTitle("Профиль") }
}
struct RegistrationView: View {
    @EnvironmentObject var store: Store
    @State private var draft = Profile()
    @State private var password = ""
    @State private var confirm = false
    @State private var imported = false
    @State private var document = ""
    @State private var notice = ""
    let documents = ["Паспорт", "СНИЛС", "Аккаунт MAX", "Выписка из диспансеров", "Справка об отсутствии справок", "Справка об обучении", "Согласие на обработку данных", "Выписка из зачётной книжки", "Справка об отсутствии задолженности"]
    var validPassword: Bool { password.count >= 10 && password.range(of: "[A-ZА-ЯЁ]", options: .regularExpression) != nil && password.range(of: "\\?[0-9]", options: .regularExpression) != nil && password.hasSuffix("!!!") && !password.hasSuffix("!!!!") }
    var body: some View { Form { Section("Сначала формальности") { TextField("Как к вам обращаться", text: $draft.name); TextField("Группа", text: $draft.group); TextField("Электронная почта", text: $draft.email).keyboardType(.emailAddress).textInputAutocapitalization(.never); TextField("Номер телефона (учебный)", text: $draft.phone).keyboardType(.phonePad); DatePicker("Дата рождения", selection: $draft.birthday, in: ...Date(), displayedComponents: .date) }; Section("Пакет документов — демонстрация") { Text("Используйте только тестовые файлы. Сохраняется название, содержимое не копируется и не отправляется.").font(.caption); ForEach(documents, id: \.self) { d in Button { document = d; imported = true } label: { HStack { Text(d); Spacer(); Image(systemName: draft.documents[d] == nil ? "paperclip" : "checkmark.circle.fill") } }; if let f = draft.documents[d] { Text(f).font(.caption).foregroundStyle(.secondary) } } }; Section("Согласование пароля") { SecureField("Пароль (учебный)", text: $password); Text("Не менее 10 символов, заглавная буква, знак ? перед цифрой, ровно три ! в конце").font(.caption); if !password.isEmpty { Text(validPassword ? "Требования выполнены" : "Требования не выполнены").foregroundStyle(validPassword ? .green : .red) } }; Section { Button("Подать заявление") { draft.submitted = Date(); store.profile = draft; store.save(); confirm = true }.disabled(draft.name.isEmpty || draft.group.isEmpty || !draft.email.contains("@") || !validPassword); Button("Сохранить профиль без согласования") { store.profile = draft; store.save(); confirm = true } } }.navigationTitle("Настройки профиля").onAppear { draft = store.profile }.fileImporter(isPresented: $imported, allowedContentTypes: [.pdf,.jpeg,.png]) { result in do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0; guard size <= 20 * 1024 * 1024 else { notice = "Выберите файл размером до 20 МБ"; return }; draft.documents[document] = url.lastPathComponent } catch { notice = "Не удалось открыть файл" } }.alert("Данные сохранены", isPresented: $confirm) { Button("OK") {} }.alert("Документы", isPresented: Binding(get: { !notice.isEmpty }, set: { if !$0 { notice = "" } })) { Button("OK") { notice = "" } } message: { Text(notice) } }
}
struct SubscriptionView: View { @EnvironmentObject var store: Store; @State private var agreed = false; var body: some View { Form { Section("Подготовка без ограничений") { Label("Все дисциплины", systemImage: "books.vertical"); Label("Подробный разбор", systemImage: "list.bullet.clipboard"); Label("Неограниченное повторение", systemImage: "arrow.clockwise"); Text("Учебная имитация подписки. Оплата не производится.").font(.caption) }; Section("Согласование подписки") { Toggle("Ознакомлен с демонстрационными условиями", isOn: $agreed); Button("Передать на согласование") { store.profile.subscription = Date(); store.save() }.disabled(!agreed); if let d = store.profile.subscription { Text("Заявление находится на согласовании"); Text("Подано: " + d.formatted(date: .abbreviated, time: .omitted)) } } }.navigationTitle("Оформление подписки") } }

// Native reconstruction of the six registration screens in the supplied Flutter bundle.
struct EntryView: View {
    @AppStorage("registrationCompleteV2") private var registered = false
    var body: some View {
        if registered { RootView() }
        else { OnboardingView { registered = true } }
    }
}
struct OnboardingView: View {
    @EnvironmentObject var store: Store
    let completion: () -> Void
    @State private var step = 0
    @State private var name = "Студент Обыкновенный"
    @State private var group = "АС-23-04"
    @State private var email = "student@example.com"
    @State private var password = "Сессия2026!"
    @State private var phone = "+7 (000) 000-00-00"
    @State private var year = 1
    @State private var month = 1
    @State private var day = 1
    @State private var offer = false
    @State private var subscription = false
    @State private var document: String? = nil
    @State private var files: [String:String] = [:]
    @State private var importing = false
    @State private var error = ""
    private let blue = Color(red: 11/255, green: 94/255, blue: 215/255)
    private let titles = ["Сначала формальности", "Пакет документов", "Это ваш номер?", "Дата рождения", "Согласование пароля", "Согласование регистрации"]
    private let offers = ["Регистрация без согласований", "Пропустить проверку документов", "Ввести номер самостоятельно", "Выбрать дату без пролистывания", "Создать пароль без ограничений", "Ускорить рассмотрение заявления"]
    private let prices = [149,179,199,249,289,659]
    private let docs = [("Паспорт","Все страницы"),("СНИЛС","Страховой номер"),("Аккаунт MAX","Подтверждение учётной записи"),("Выписка из диспансеров","Заключения специалистов"),("Справка об отсутствии справок","Подписанный экземпляр"),("Справка об обучении","Текущий семестр"),("Согласие на обработку данных","Подписанный экземпляр"),("Выписка из зачётной книжки","Все дисциплины"),("Справка об отсутствии задолженности","По месту обучения")]
    private let checks = ["Не менее 10 символов","Одна заглавная буква и цифра","Ровно три знака ! в конце","Знак ? непосредственно перед цифрой"]
    private let stages = ["Проверка анкеты","Идентификация пользователя","Проверка документов","Согласование кафедрой","Рассмотрение учебной частью","Подтверждение доступа","Активация учётной записи"]
    private var valid: [Bool] { [password.count >= 10, password.range(of: "[A-ZА-ЯЁ]", options: .regularExpression) != nil && password.range(of: "[0-9]", options: .regularExpression) != nil, password.hasSuffix("!!!") && !password.hasSuffix("!!!!"), password.range(of: "\\?[0-9]", options: .regularExpression) != nil] }
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }
    private var first: Date { calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date() }
    private var days: Int { calendar.range(of: .day, in: .month, for: first)?.count ?? 31 }
    private var offset: Int { (calendar.component(.weekday, from: first) + 5) % 7 }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack { if step > 0 { Button { step -= 1 } label: { Image(systemName: "arrow.left").font(.title2) } }; Text(titles[step]).font(.system(size: 24, weight: .semibold)); Spacer() }
                Divider()
                content
                Button { subscription = true } label: { VStack(alignment: .leading, spacing: 8) { Text(offers[step]).font(.system(size: step == 2 ? 23 : 15, weight: .semibold)); Text("\(prices[step]) ₽ / месяц · подключить").font(.subheadline) }.frame(maxWidth: .infinity, alignment: .leading).padding(step == 2 ? 22 : 16).foregroundStyle(.white).background(blue, in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain)
            }.padding(20).frame(maxWidth: 560)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 234/255, green: 240/255, blue: 248/255)).foregroundStyle(Color(red: 23/255, green: 43/255, blue: 77/255)).preferredColorScheme(.light).tint(blue)
        .sheet(isPresented: $offer) { VStack(spacing: 20) { HStack { Spacer(); Button { offer = false } label: { Image(systemName: "xmark").padding() } }; Text(offers[step]).font(.title2.bold()); Text("\(prices[step]) ₽ / месяц").font(.title); primary("Подключить доступ") { offer = false; subscription = true }; primary("Продолжить", outlined: true) { offer = false; advance() }; Spacer() }.padding(24).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $subscription) { NavigationStack { SubscriptionView().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { subscription = false } } } } }
        .sheet(isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } })) { VStack(spacing: 20) { Text(files[document ?? ""] == nil ? "Прикрепить документ" : "Документ прикреплён").font(.title2.bold()); Text(document ?? ""); if let f = files[document ?? ""] { Text(f); primary("Вернуться к документам") { document = nil }; primary("Заменить файл", outlined: true) { importing = true } } else { primary("Выбрать файл") { importing = true }; Text("PDF, JPG или PNG · до 20 МБ").font(.caption); primary("Сделать фото", outlined: true) { error = "Камера в этой учебной сборке недоступна. Можно выбрать файл." } }; Spacer() }.padding(24).fileImporter(isPresented: $importing, allowedContentTypes: [.pdf,.image]) { result in do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 20 * 1024 * 1024 else { error = "Выберите файл размером до 20 МБ"; return }; if let key = document { files[key] = url.lastPathComponent } } catch { self.error = "Не удалось прикрепить документ" } }.alert("Документы", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) { Button("OK") { error = "" } } message: { Text(error) } }
    }
    @ViewBuilder private var content: some View {
        switch step {
        case 0:
            Text("Заявление на доступ к заданиям").frame(maxWidth: .infinity).padding(.bottom, 18)
            field("Как к вам обращаться", $name); field("Группа", $group); field("Электронная почта", $email)
            primary("Подать заявление") { offer = true }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || group.trimmingCharacters(in: .whitespaces).isEmpty || email.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", options: .regularExpression) == nil)
        case 1:
            Text("Приложения к заявлению")
            ForEach(docs.indices, id: \.self) { i in Button { document = docs[i].0 } label: { HStack { Image(systemName: files[docs[i].0] == nil ? "paperclip" : "checkmark.circle.fill").foregroundStyle(blue); VStack(alignment: .leading) { Text(docs[i].0).font(.headline); Text(files[docs[i].0] ?? docs[i].1).font(.caption).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "chevron.right") }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 8)) }.buttonStyle(.plain) }
            primary("Продолжить") { offer = true }
        case 2:
            Text(phone).font(.title.bold()).frame(maxWidth: .infinity).padding(.vertical, 30)
            primary("Нет, попробовать ещё раз") { let n = (0..<10).map { _ in String(Int.random(in: 0...9)) }.joined(); phone = "+7 (\(n.prefix(3))) \(n.dropFirst(3).prefix(3))-\(n.dropFirst(6).prefix(2))-\(n.suffix(2))" }
            primary("Подтвердить номер", outlined: true) { offer = true }
        case 3:
            Text(["Январь","Февраль","Март","Апрель","Май","Июнь","Июль","Август","Сентябрь","Октябрь","Ноябрь","Декабрь"][month-1] + String(format: " %04d", year)).font(.title2.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 8) { ForEach(["ПН","ВТ","СР","ЧТ","ПТ","СБ","ВС"], id: \.self) { Text($0).font(.caption) }; ForEach(0..<(offset+days), id: \.self) { i in if i < offset { Color.clear.frame(height: 36) } else { Button { day = i-offset+1 } label: { Text("\(i-offset+1)").frame(maxWidth: .infinity).frame(height: 36).background(day == i-offset+1 ? blue : .white).foregroundStyle(day == i-offset+1 ? .white : .primary) } } } }
            primary("На месяц вперёд", outlined: true) { if month == 12 { month = 1; year += 1 } else { month += 1 }; day = min(day, days) }
            primary("Подтвердить дату") { offer = true }
        case 4:
            field("Пароль", $password)
            ForEach(checks.indices, id: \.self) { i in Label(checks[i], systemImage: valid[i] ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(valid[i] ? .green : .red).font(.subheadline) }
            if valid.contains(false) { Text("Требования не выполнены") }
            primary("Согласовать") { offer = true }.disabled(valid.contains(false))
        default:
            Text("День 1 из 120").font(.title.bold())
            ForEach(stages, id: \.self) { stage in Label(stage, systemImage: "clock").padding(8) }
            primary("Продолжить без согласования") { offer = true }
        }
    }
    private func field(_ label: String, _ value: Binding<String>) -> some View { VStack(alignment: .leading, spacing: 8) { Text(label); TextField(label, text: value).textInputAutocapitalization(.never).padding(13).background(.white, in: RoundedRectangle(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).stroke(.gray.opacity(0.35))) } }
    private func primary(_ title: String, outlined: Bool = false, action: @escaping () -> Void) -> some View { Button(action: action) { Text(title).font(.system(size: 16, weight: .medium)).frame(maxWidth: .infinity).padding(14).foregroundStyle(outlined ? blue : .white).background(outlined ? Color.white : blue, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(blue)) }.buttonStyle(.plain) }
    private func advance() { if step < 5 { step += 1 } else { store.profile.name = name; store.profile.group = group; store.profile.email = email; store.profile.phone = phone; store.profile.birthday = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(); store.profile.documents = files; store.profile.submitted = Date(); store.save(); completion() } }
}
