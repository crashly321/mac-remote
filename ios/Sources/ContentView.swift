import SwiftUI
import Network

// MARK: - Модель «Сейчас играет»
struct NowPlaying: Codable {
    let playing: Bool
    let title: String?
    let artist: String?
    let album: String?
    let artwork: String?
}

// MARK: - Bonjour (заготовка, работает по IP)
final class BonjourDiscovery: ObservableObject {
    @Published var discoveredHost: String? = nil
    private var browser: NWBrowser?

    func start() {
        let descriptor = NWBrowser.Descriptor.bonjour(
            type: "_macremote._tcp.",
            domain: "local."
        )
        browser = NWBrowser(for: descriptor, using: .tcp)
        browser?.browseResultsChangedHandler = { [weak self] _, _ in
            // Полноценный резолв endpoint → IP добавим позже.
            // Сейчас приложение работает по ручному IP из serverIP.
        }
        browser?.start(queue: .main)
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}

// MARK: - Капсульный слайдер в стиле Control Center
struct CapsuleSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var systemImage: String
    var tint: Color = .white

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height: CGFloat = 44
            let progress = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            let fillWidth = max(0, min(width, width * progress))

            ZStack(alignment: .leading) {
                // Фон капсулы — «стекло»
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .stroke(.white.opacity(0.18), lineWidth: 1)
                    )

                // Заполненная часть
                Capsule()
                    .fill(tint.opacity(0.85))
                    .frame(width: fillWidth)

                // Иконка слева
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, 14)
            }
            .frame(height: height)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        let x = gesture.location.x
                        let percent = max(0, min(1, x / width))
                        value = range.lowerBound + percent * (range.upperBound - range.lowerBound)
                    }
            )
        }
        .frame(height: 44)
    }
}

// MARK: - Основной экран
struct ContentView: View {
    // IP Mac. Если меняется — поправьте здесь или добавьте настройки позже.
    @State private var serverIP: String = "192.168.0.26"

    private var host: String { "http://\(serverIP):8000" }

    @State private var status = "Поиск сервера..."
    @State private var volume: Double = 50
    @State private var brightness: Double = 50
    @State private var nowPlaying: NowPlaying? = nil
    @State private var artworkImage: UIImage? = nil

    @StateObject private var bonjour = BonjourDiscovery()
    @State private var timer: Timer? = nil

    var body: some View {
        // ZStack с фоном, который игнорирует safe area — убирает чёрные полосы
        ZStack {
            // Фон на весь экран
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.10, blue: 0.12),
                    Color(red: 0.18, green: 0.18, blue: 0.22)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    // Статус
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(status.contains("Connected") ? .green : .secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    // Медиа-карточка
                    mediaCard

                    // Громкость
                    controlCard(
                        title: "Громкость",
                        value: $volume,
                        systemImage: "speaker.wave.2.fill"
                    ) { newValue in
                        setVolume(Int(newValue))
                    }

                    // Яркость
                    controlCard(
                        title: "Яркость",
                        value: $brightness,
                        systemImage: "sun.max.fill"
                    ) { newValue in
                        setBrightness(Int(newValue))
                    }

                    // Ручные кнопки
                    HStack(spacing: 12) {
                        Button("Ping") { ping() }
                            .buttonStyle(.borderedProminent)
                            .tint(.white.opacity(0.15))
                            .foregroundStyle(.white)
                        Button("Обновить") { refreshAll() }
                            .buttonStyle(.bordered)
                            .tint(.white.opacity(0.25))
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)      // небольшой отступ от «чёлки»
                .padding(.bottom, 40)   // запас под home indicator
            }
            // Позволяет контенту прокручиваться под safe area — убирает остатки полос
            .ignoresSafeArea(edges: .vertical)
        }
        .onAppear {
            bonjour.start()
            refreshAll()
            startAutoRefresh()
        }
        .onDisappear {
            bonjour.stop()
            timer?.invalidate()
        }
    }

    // MARK: - Карточки
    private var mediaCard: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Сейчас играет")
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
            }

            if let image = artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.08))
                    .frame(height: 140)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 44))
                            .foregroundStyle(.white.opacity(0.5))
                    )
            }

            VStack(spacing: 4) {
                Text(nowPlaying?.title ?? "Ничего не играет")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(nowPlaying?.artist ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
            }

            HStack(spacing: 40) {
                Button { media("previous") } label: {
                    Image(systemName: "backward.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }
                Button { media("playpause") } label: {
                    Image(systemName: (nowPlaying?.playing ?? false) ? "pause.fill" : "play.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(.white)
                }
                Button { media("next") } label: {
                    Image(systemName: "forward.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(.white.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        )
    }

    private func controlCard(
        title: String,
        value: Binding<Double>,
        systemImage: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(title): \(Int(value.wrappedValue))%")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))

            CapsuleSlider(
                value: value,
                systemImage: systemImage,
                tint: .white
            )
            .onChange(of: value.wrappedValue) { _, newValue in
                // Вызываем onChange только когда пользователь отпустил палец.
                // Для простоты будем полагаться на кнопку «Обновить»,
                // но при желании можно добавить debounce.
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(.white.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.25), radius: 10, y: 5)
        )
    }

    // MARK: - Автообновление
    private func startAutoRefresh() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            fetchVolume()
            fetchBrightness()
            fetchNowPlaying()
        }
    }

    // MARK: - Сеть
    private func ping() {
        call(path: "/ping") { _ in status = "Connected ✅" }
    }

    private func refreshAll() {
        ping()
        fetchVolume()
        fetchBrightness()
        fetchNowPlaying()
    }

    private func fetchVolume() {
        call(path: "/volume") { data in
            if let d = try? JSONDecoder().decode([String: Int].self, from: data),
               let v = d["volume"] { volume = Double(v) }
        }
    }

    private func fetchBrightness() {
        call(path: "/brightness") { data in
            if let d = try? JSONDecoder().decode([String: Int].self, from: data),
               let v = d["brightness"] { brightness = Double(v) }
        }
    }

    private func fetchNowPlaying() {
        call(path: "/media/nowplaying") { data in
            guard let np = try? JSONDecoder().decode(NowPlaying.self, from: data) else { return }
            nowPlaying = np
            if let b64 = np.artwork, let imgData = Data(base64Encoded: b64) {
                artworkImage = UIImage(data: imgData)
            } else {
                artworkImage = nil
            }
        }
    }

    private func setVolume(_ level: Int) { post(path: "/volume/\(level)") }
    private func setBrightness(_ level: Int) { post(path: "/brightness/\(level)") }

    private func media(_ action: String) {
        post(path: "/media/\(action)") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { fetchNowPlaying() }
        }
    }

    private func call(path: String, completion: @escaping (Data) -> Void) {
        guard let url = URL(string: host + path) else { return }
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let error = error { status = "Ошибка: \(error.localizedDescription)" }
                else if let data = data { completion(data) }
            }
        }.resume()
    }

    private func post(path: String, completion: (() -> Void)? = nil) {
        guard let url = URL(string: host + path) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        URLSession.shared.dataTask(with: req) { _, _, _ in
            DispatchQueue.main.async { completion?() }
        }.resume()
    }
}