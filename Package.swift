// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Fiske",
    platforms: [.macOS(.v14)],
    targets: [
        // Saf C: parmak koordinatlarından hareketi tanır. macOS'e bağımlı değildir.
        .target(name: "CGesture"),
        // Menü çubuğu uygulaması: pencere, masaüstü ve ekran görüntüsü işleri.
        .executableTarget(name: "Fiske", dependencies: ["CGesture"]),
    ]
)
