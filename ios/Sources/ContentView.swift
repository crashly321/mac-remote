import SwiftUI

struct ContentView: View {
    private let host = "http://192.168.0.26:8000"

    @State private var status = "Не подключено"
    @State private var volume: Double = 50
    @State private var isDragging = false

    var body: some View {
        VStack(spacing: 24) {
            Text(status)
                .font(.headline)
                .foregroundStyle(status.contains("Connected") ? .green : .secondary)

            VStack(alignment: .leading, spacing: 8) {
                Text("Громкость: \(Int(volume))%")
                Slider(value: $volume, in: 0...100, step: 1) { editing in
                    isDragging = editing
                    if !editing { setVolume(Int(volume)) }
                }
            }

            HStack(spacing: 16) {
                Button("Ping") { ping() }
                    .buttonStyle(.borderedProminent)
                Button("Прочитать громкость") { fetchVolume() }
                    .buttonStyle(.bordered)
            }

            Spacer()
        }
        .padding()
    }

    private func ping() {
        call(path: "/ping") { result in
            switch result {
            case .success:
                status = "Connected ✅"
            case .failure(let error):
                status = "Ошибка: \(error.localizedDescription)"
            }
        }
    }

    private func fetchVolume() {
        call(path: "/volume") { result in
            switch result {
            case .success(let data):
                if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let v = dict["volume"] as? Int {
                    volume = Double(v)
                }
            case .failure(let error):
                status = "Ошибка: \(error.localizedDescription)"
            }
        }
    }

    private func setVolume(_ level: Int) {
        guard let url = URL(string: "\(host)/volume/\(level)") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        URLSession.shared.dataTask(with: request).resume()
    }

    private func call(path: String, completion: @escaping (Result<Data, Error>) -> Void) {
        guard let url = URL(string: host + path) else { return }
        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                if let error = error { completion(.failure(error)) }
                else if let data = data { completion(.success(data)) }
            }
        }.resume()
    }
}
