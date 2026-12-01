import SwiftUI
import Network

// MARK: - Модели данных
struct NowPlaying: Codable {
    let playing: Bool
    let title: String?
    let artist: String?
    let album: String?
    let artwork: String?
}

// MARK: - Bonjour-поиск сервера
final class BonjourDiscovery: ObservableObject {
    @Published var discoveredHost: String? = nil
    private var browser: NWBrowser?

    func start() {
        let descriptor = NWBrowser.Descriptor.bonjour(
            type: "_macremote._tcp.",
            domain: "local."
        )
        browser = NWBrowser(for: descriptor, using: .tcp)
        browser?.browseResultsChangedHandler = { [weak self] results, _ in
            for result in results {
                if case let .service(name: _, type: _, domain: _, interface: _) = result.endpoint {
                    // В реальном проекте здесь нужно резолвить endpoint в IP.
                    // Для простоты считаем, что сервер объявляет себя по имени.
                    // Пока оставим возможность ручного ввода IP.
                }
            }
        }
        browser?.start(queue: .main)
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}

// MARK: - Основной экран
struct ContentView: View {
    // Если Bonjour не найдёт сервер, используется этот IP.
    // Позже можно заменить на настройку в приложении.
    private var host: String { "http://\(serverIP):8000" }
    @State private var serverIP: String = "192.168.0.26"

    @State private var status = "Поиск сервера..."
    @State private var volume: Double = 50
    @State private var brightness: Double = 50
    @State private var nowPlaying: NowPlaying? = nil
    @State private var artworkImage: UIImage? = nil

    @StateObject private var bonjour = BonjourDiscovery()
    @State private var timer: Timer? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Статус
                Text(status)
                    .font(.caption)
                    .foregroundStyle(status.contains("Connected") ? .green : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // --- Медиа-карточка ---
                mediaCard

                // --- Громкость ---
                controlCard(
                    title: "Громкость",
                    value: $volume,
                    systemImageLow: "speaker.fill",
                    systemImageHigh: "speaker.wave.3.fill"
                ) { newValue in
                    setVolume(Int(newValue))
                }

                // --- Яркость ---
                controlCard(
                    title: "Яркость",
                    value: $brightness,
                    systemImageLow: "sun.min",
                    systemImageHigh: "sun.max.fill"
                ) { newValue in
                    setBrightness(Int(newValue))
                }

                // Кнопки ручного управления
                HStack(spacing: 12) {
                    Button("Ping") { ping() }
                        .buttonStyle(.borderedProminent)
                    Button("Обновить") { refreshAll() }
                        .buttonStyle(.bordered)
                }
                .padding(.top, 8)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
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
                Spacer()
            }

            if let image = artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.secondary.opacity(0.15))
                    .frame(height: 140)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 44))
                            .foregroundStyle(.secondary)
                    )
            }

            VStack(spacing: 4) {
                Text(nowPlaying?.title ?? "Ничего не играет")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text(nowPlaying?.artist ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 40) {
                Button { media("previous") } label: {
                    Image(systemName: "backward.fill").font(.title2)
                }
                Button { media("playpause") } label: {
                    Image(systemName: (nowPlaying?.playing ?? false) ? "pause.fill" : "play.fill")
                        .font(.system(size: 36))
                }
                Button { media("next") } label: {
                    Image(systemName: "forward.fill").font(.title2)
                }
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func controlCard(
        title: String,
        value: Binding<Double>,
        systemImageLow: String,
        systemImageHigh: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(title): \(Int(value.wrappedValue))%")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Image(systemName: systemImageLow)
                    .foregroundStyle(.secondary)
                Slider(value: value, in: 0...100, step: 1) { editing in
                    if !editing { onChange(value.wrappedValue) }
                }
                Image(systemName: systemImageHigh)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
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