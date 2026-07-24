import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @ObservedObject private var mangaManager = MangaManager.shared
    
    var body: some View {
        Group {
            if mangaManager.selectedManga == nil {
                MangaLibraryView(mangaManager: mangaManager)
            } else {
                MangaReaderView(mangaManager: mangaManager)
            }
        }
        .preferredColorScheme(.dark)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var urls: [URL] = []
        let group = DispatchGroup()
        
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
                defer { group.leave() }
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                urls.append(url)
            }
        }
        
        group.notify(queue: .main) {
            for url in urls {
                mangaManager.addManga(from: url)
            }
        }
        return true
    }
}
