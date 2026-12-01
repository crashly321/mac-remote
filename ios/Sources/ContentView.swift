import SwiftUI

struct NowPlaying: Codable {
    let playing: Bool
    let title: String?
    let artist: String?
    let album: String?
    let artwork: String?   // base64
}

struct ContentView: View {
    private let host = "http://192.168.0.26:8000"

    @State private var status = "Не подключено"
    @State private var volume: Double = 50
    @State private var brightness: Double = 50
    @State private var nowPlaying: NowPlaying? = nil
    @State private var artworkImage: UIImage? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {

                // Статус
                Text(status)
                    .font(.headline)
                    .foregroundStyle(status.contains("Connected") ? .green : .secondary)

                // --- Медиа-превью ---
                GroupBox("Сейчас играет") {
                    VStack(spacing: 12) {
                        if let image = artworkImage {
                            Image(uiImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 200)
                                .cornerRadius(12)
                        } else {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.secondary.opacity(0.2))
                                .frame(height: 160)
                                .overlay(Image(systemName: "music.note")
                                    .font(.system(size: 48))
                                    .foregroundStyle(.secondary))
                        }

                        Text(nowPlaying?.title ?? "Ничего не играет")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Text(nowPlaying?.artist ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 32) {
                            Button { media("previous") } label: {
                                Image(systemName: "backward.fill").font(.title)
                            }
                            Button { media("playpause") } label: {
                                Image(systemName: (nowPlaying?.playing ?? false) ? "pause.fill" : "play.fill")
                                    .font(.system(size: 40))
                            }
                            Button { media("next") } label: {
                                Image(systemName: "forward.fill").font(.title)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                }

                // --- Громкость ---
                GroupBox("Громкость: \(Int(volume))%") {
                    HStack(spacing: 12) {
                        Image(systemName: "speaker.fill")
                        Slider(value: $volume, in: 0...100, step: 1) { editing in
                            if !editing { setVolume(Int(volume)) }
                        }
                        Image(systemName: "speaker.wave.3.fill")
                    }
                }

                // --- Яркость ---
                GroupBox("Яркость: \(Int(brightness))%") {
                    HStack(spacing: 12) {
                        Image(systemName: "sun.min")
                        Slider(value: $brightness, in: 0...100, step: 1) { editing in
                            if !editing { setBrightness(Int(brightness)) }
                        }
                        Image(systemName: "sun.max.fill")
                    }
                }

                // Кнопки
                HStack(spacing: 16) {
                    Button("Ping") { ping() }.buttonStyle(.borderedProminent)
                    Button("Обновить") { refreshAll() }.buttonStyle(.bordered)
                }
                .padding(.bottom, 40)
            }
            .padding()
        }
        .onAppear { refreshAll() }
    }

    // MARK: - Actions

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
            if let b64 = np.artwork,
               let imgData = Data(base64Encoded: b64) {
                artworkImage = UIImage(data: imgData)
            } else {
                artworkImage = nil
            }
        }
    }

    private func setVolume(_ level: Int) {
        post(path: "/volume/\(level)")
    }

    private func setBrightness(_ level: Int) {
        post(path: "/brightness/\(level)")
    }

    private func media(_ action: String) {
        post(path: "/media/\(action)") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { fetchNowPlaying() }
        }
    }

    // MARK: - Networking

    private func call(path: String, completion: @escaping (Data) -> Void) {
        guard let url = URL(string: host + path) else { return }
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let error = error {
                    status = "Ошибка: \(error.localizedDescription)"
                } else if let data = data {
                    completion(data)
                }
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