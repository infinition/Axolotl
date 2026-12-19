import AxolotlKit
import AxolotlModules
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

private actor CoverCache {
    static let shared = CoverCache()
    let cache = NSCache<NSString, NSImage>()

    init() { cache.countLimit = 96 }

    func cover(_ book: LibraryBook) -> NSImage? {
        let key = "\(book.id):\(book.revision.timeIntervalSince1970)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard !Task.isCancelled else { return nil }
        let image: NSImage?
        if book.isPDF {
            guard let document = PDFDocument(url: book.url) else { return nil }
            image = withExtendedLifetime(document) {
                document.page(at: 0)?.thumbnail(of: CGSize(width: 212, height: 282), for: .cropBox)
            }
        } else {
            image = (try? EPUBBook(url: book.url))?.cover(size: 300).map { NSImage(cgImage: $0, size: .zero) }
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}

@MainActor
final class BookLibrary: ObservableObject {
    @Published var books = [LibraryBook]()
    @Published var root = UserDefaults.standard.string(forKey: "books.root").map { URL(fileURLWithPath: $0, isDirectory: true) }
    @Published var folder = ""
    @Published var query = ""
    @Published var onlyStars = false
    @Published var working = false
    @Published var errorKey: String?
    @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "books.stars") ?? [])
    @Published var pages = UserDefaults.standard.dictionary(forKey: "books.page") as? [String: Int] ?? [:]
    @Published var totals = UserDefaults.standard.dictionary(forKey: "books.count") as? [String: Int] ?? [:]
    @Published var recent = UserDefaults.standard.stringArray(forKey: "books.recent") ?? []
    private var scan: Task<[LibraryBook], Error>?
    private var revision = UUID()
    private let reader = DesktopReader()

    var last: LibraryBook? { books.first { $0.id == recent.first } }
    var folders: [String] {
        var result = Set<String>()
        for book in books {
            var path = book.folder
            while !path.isEmpty && result.insert(path).inserted {
                path = (path as NSString).deletingLastPathComponent
            }
        }
        return result.sorted()
    }

    var filtered: [LibraryBook] {
        books.filter { (!onlyStars || favorites.contains($0.id)) && $0.matches(query, folder: folder) }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = root
        guard panel.runModal() == .OK, let url = panel.url else { return }
        root = url
        UserDefaults.standard.set(url.path, forKey: "books.root")
        books = []
        folder = ""
        query = ""
        onlyStars = false
        reload()
    }

    func reload() {
        guard let root else { return }
        errorKey = nil
        scan?.cancel()
        let token = UUID()
        revision = token
        let job = Task.detached(priority: .utility) { try LibraryBook.scan(root) }
        scan = job
        Task {
            let result = await job.result
            guard token == revision else { return }
            switch result {
            case .success(let list):
                books = list
                if !folders.contains(folder) { folder = "" }
            case .failure: books = []; errorKey = "books_access"
            }
            scan = nil
        }
    }

    func add() {
        guard let root, !working else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.pdf, .epub]
        guard panel.runModal() == .OK else { return }
        let destination = root.appendingPathComponent(folder, isDirectory: true)
        let urls = panel.urls
        working = true
        Task {
            let failed = await Task.detached(priority: .utility) {
                var failed = false
                for file in urls {
                    do {
                        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { failed = true; continue }
                        try FileManager.default.copyItem(at: file, to: destination.appendingPathComponent(file.lastPathComponent))
                    } catch { failed = true }
                }
                return failed
            }.value
            working = false
            onlyStars = false
            query = ""
            reload()
            if failed { errorKey = "books_copy_error" }
        }
    }

    func toggle(_ book: LibraryBook) {
        if !favorites.insert(book.id).inserted { favorites.remove(book.id) }
        UserDefaults.standard.set(Array(favorites), forKey: "books.stars")
    }

    func open(_ book: LibraryBook, catalog: LocalizationCatalog, onOpen: @escaping () -> Void) {
        guard !working else { return }
        working = true
        errorKey = nil
        Task { [self] in
            let document = await Task.detached(priority: .userInitiated) { () -> PDFDocument? in
                if book.isPDF { return PDFDocument(url: book.url) }
                guard let data = try? EPUBBook(url: book.url).paginated() else { return nil }
                return PDFDocument(data: data)
            }.value
            working = false
            guard let document, !document.isLocked, document.pageCount > 0 else { errorKey = "books_invalid"; return }
            recent = Array(([book.id] + recent.filter { $0 != book.id }).prefix(50))
            totals[book.id] = document.pageCount
            UserDefaults.standard.set(recent, forKey: "books.recent")
            UserDefaults.standard.set(totals, forKey: "books.count")
            onOpen()
            reader.show(document, title: book.title, page: pages[book.id] ?? 0, catalog: catalog) { [weak self] page in
                guard let self else { return }
                self.pages[book.id] = page
                UserDefaults.standard.set(self.pages, forKey: "books.page")
            }
        }
    }
}

struct LibraryPane: View {
    @ObservedObject var library: BookLibrary
    let catalog: LocalizationCatalog
    let palette: AxolotlPalette
    let onOpen: () -> Void
    @AppStorage("books.list") private var list = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button { library.choose() } label: {
                    Label(library.root?.lastPathComponent ?? catalog.text("books_choose"), systemImage: "folder.fill")
                        .lineLimit(1).foregroundStyle(palette.secondaryAccent)
                }.help(catalog.text("books_choose"))
                if library.root != nil {
                    icon("plus", "books_add") { library.add() }
                    icon("arrow.clockwise", "books_refresh") { library.reload() }
                    Spacer()
                    Picker("", selection: $library.folder) {
                        Text(catalog.text("books_all")).tag("")
                        ForEach(library.folders, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(maxWidth: 178)
                    icon(library.onlyStars ? "star.fill" : "star", "books_stars") { library.onlyStars.toggle() }
                    icon(list ? "square.grid.2x2" : "list.bullet", "books_mode") { list.toggle() }
                }
            }
            if library.root != nil {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(palette.muted)
                    TextField(catalog.text("books_search"), text: $library.query)
                        .textFieldStyle(.plain)
                        .onSubmit { if let first = library.filtered.first { open(first) } }
                    if !library.query.isEmpty { icon("xmark.circle.fill", "books_clear") { library.query = "" } }
                    if let book = library.last {
                        Button { open(book) } label: {
                            Label(catalog.text("books_resume") + " · " + book.title, systemImage: "book.fill")
                                .lineLimit(1).foregroundStyle(palette.accent).frame(maxWidth: 230, alignment: .trailing)
                        }.help(book.title)
                    }
                }.padding(9).background(palette.elevated, in: RoundedRectangle(cornerRadius: 10))
            }
            if library.working { ProgressView().controlSize(.small) }
            if let error = library.errorKey { Text(catalog.text(error)).foregroundStyle(.orange) }
            let books = library.filtered
            if books.isEmpty {
                Spacer()
                Image(systemName: "books.vertical").font(.largeTitle).foregroundStyle(palette.accent)
                Text(catalog.text(library.root == nil ? "books_intro" : "books_empty")).foregroundStyle(palette.muted)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: list ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 118), spacing: 10)], spacing: 10) {
                        ForEach(books) { book in
                            tile(book)
                        }
                    }
                }
            }
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(palette.foreground)
        .buttonStyle(.plain).disabled(library.working)
        .onAppear { library.reload() }
    }

    private func icon(_ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 22, height: 22) }
            .help(catalog.text(key)).accessibilityLabel(catalog.text(key))
    }

    private func open(_ book: LibraryBook) {
        library.open(book, catalog: catalog, onOpen: onOpen)
    }

    private func tile(_ book: LibraryBook) -> some View {
        let starred = library.favorites.contains(book.id)
        let favorite = icon(starred ? "star.fill" : "star", starred ? "unfavorite" : "favorite") { library.toggle(book) }
            .foregroundStyle(starred ? .yellow : .white).background(.black.opacity(0.65), in: Circle())
        let title = VStack(alignment: .leading, spacing: 4) {
            Text(book.title).fontWeight(.semibold).lineLimit(1)
            HStack(spacing: 4) {
                Text(book.url.pathExtension.uppercased())
                if list { Text(book.folder).lineLimit(1) }
                Spacer(minLength: 0)
                if let total = library.totals[book.id] {
                    let progress = Double((library.pages[book.id] ?? 0) + 1) / Double(max(1, total))
                    ProgressView(value: min(progress, 1)).tint(palette.accent).frame(width: 38)
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                }
            }.font(.system(size: 10)).foregroundStyle(palette.muted).frame(height: 14)
        }
        return HStack {
            Button { open(book) } label: {
                if list {
                    HStack { BookCover(book: book).frame(width: 34, height: 44); title }
                } else {
                    VStack { BookCover(book: book).frame(height: 111); title }
                }
            }.help(book.url.path)
            if list { favorite }
        }
        .padding(8).background(palette.elevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) { if !list { favorite.padding(6) } }
        .contextMenu {
            Button(catalog.text("books_finder")) { NSWorkspace.shared.activateFileViewerSelecting([book.url]) }
            Button(catalog.text("books_external")) { NSWorkspace.shared.open(book.url) }
        }
    }
}

private struct BookCover: View {
    let book: LibraryBook
    @State private var cover: NSImage?
    var body: some View {
        Group {
            if let cover { Image(nsImage: cover).resizable().scaledToFit() }
            else {
                RoundedRectangle(cornerRadius: 4).fill(.indigo.gradient).aspectRatio(0.72, contentMode: .fit)
                    .overlay { Image(systemName: "book.closed.fill").foregroundStyle(.white) }
            }
        }
        .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
        .task(id: book) { cover = await CoverCache.shared.cover(book) }
    }
}
