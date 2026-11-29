import PhotosUI
import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("exerciseID") private var exerciseID = Exercise.squat.id
    @AppStorage("frontCamera") private var frontCamera = false
    @State private var showExercises = false
    @State private var pickedVideo: PhotosPickerItem?
    @State private var importedURL: URL?
    @State private var importID: UUID?
    @State private var importTask: Task<Void, Never>?
    @State private var session: SessionConfig?
    @State private var error: String?
    @State private var showSettings = false

    private var exercise: Exercise { Exercise.all.first { $0.id == exerciseID } ?? .squat }
    private var loadingVideo: Bool { importID != nil }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        if typeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(exercise.group).font(.subheadline).foregroundStyle(AppTheme.accent)
                                changeExerciseButton
                            }
                        } else {
                            HStack {
                                Label(exercise.group, systemImage: "figure.strengthtraining.traditional")
                                    .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.accent)
                                Spacer()
                                changeExerciseButton
                            }
                        }
                        Text(exercise.title).font(.title2.bold())
                            .accessibilityIdentifier("selectedExercise")
                        Text(exercise.setupTip).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 8)
                }

                Section("Start a set") {
                    if loadingVideo {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Loading video…")
                            Spacer()
                            Button("Cancel", role: .cancel) { cancelImport() }
                        }
                    } else {
                        Picker("Camera", selection: $frontCamera) {
                            Text("Back camera").tag(false)
                            Text("Front camera").tag(true)
                        }
                        .pickerStyle(.segmented)
                        Button { openCamera(exercise) } label: {
                            SessionActionLabel(title: "Open camera", symbol: "camera.fill", primary: true)
                        }
                        .buttonStyle(ActionPressStyle()).listRowSeparator(.hidden)
                        PhotosPicker(selection: $pickedVideo, matching: .videos) {
                            SessionActionLabel(title: "Analyze a video", symbol: "film", primary: false)
                        }
                        .buttonStyle(ActionPressStyle()).listRowSeparator(.hidden)
                    }
                }

                if !SessionHistory.shared.sessions.isEmpty {
                    Section("Recent sets") {
                        ForEach(Array(SessionHistory.shared.sessions.prefix(3))) { saved in
                            NavigationLink {
                                SavedSessionView(session: saved, repeatExercise: openCamera)
                            } label: { SavedSessionRow(session: saved) }
                        }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: exerciseID)
            .navigationTitle("Form Coach")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { HistoryView(repeatExercise: openCamera) } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("Saved sets").disabled(loadingVideo)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings").disabled(loadingVideo)
                }
            }
            .onChange(of: pickedVideo) { _, item in if let item { importVideo(item) } }
            .alert("Cannot load video", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
            .fullScreenCover(item: $session, onDismiss: {
                if let importedURL { try? FileManager.default.removeItem(at: importedURL) }
                importedURL = nil
            }) { config in SessionView(config: config) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showExercises) { ExercisePickerView(selection: $exerciseID) }
        }
    }

    private var changeExerciseButton: some View {
        Button("Change") { showExercises = true }
            .accessibilityLabel("Change exercise")
            .buttonStyle(.bordered).disabled(loadingVideo)
    }

    private func openCamera(_ selected: Exercise) {
        guard !loadingVideo else { return }
        exerciseID = selected.id
        session = SessionConfig(exercise: selected, source: .camera(front: frontCamera))
    }

    private func cancelImport() {
        importTask?.cancel()
        importTask = nil
        importID = nil
        pickedVideo = nil
    }

    private func importVideo(_ item: PhotosPickerItem) {
        cancelImport()
        let id = UUID()
        let selected = exercise
        importID = id
        importTask = Task {
            var movieURL: URL?
            defer {
                if let movieURL { try? FileManager.default.removeItem(at: movieURL) }
                if importID == id { importID = nil; importTask = nil; pickedVideo = nil }
            }
            do {
                guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                    throw CoachError.cannotRead
                }
                movieURL = movie.url
                // Allow the system photo picker to close before presenting the session.
                try await Task.sleep(for: .milliseconds(500))
                try Task.checkCancellation()
                guard importID == id else { return }
                importedURL = movie.url
                session = SessionConfig(exercise: selected, source: .video(movie.url))
                movieURL = nil
            } catch {
                if !Task.isCancelled, importID == id { self.error = error.localizedDescription }
            }
        }
    }
}

struct ExercisePickerView: View {
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @AppStorage("favoriteExerciseIDs") private var favoriteIDs = ""
    @State private var search = ""

    private var favorites: Set<String> { Set(favoriteIDs.split(separator: ",").map(String.init)) }
    private var matches: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return Exercise.all.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.group.localizedCaseInsensitiveContains(query) }
    }
    private var groups: [String] { matches.reduce(into: []) { if !$0.contains($1.group) { $0.append($1.group) } } }

    var body: some View {
        NavigationStack {
            List {
                let starred = matches.filter { favorites.contains($0.id) }
                if !starred.isEmpty { Section("Favorites") { ForEach(starred) { row($0) } } }
                ForEach(groups, id: \.self) { group in
                    let items = matches.filter { $0.group == group && !favorites.contains($0.id) }
                    if !items.isEmpty { Section(group) { ForEach(items) { row($0) } } }
                }
            }
            .overlay { if matches.isEmpty { ContentUnavailableView.search(text: search) } }
            .sensoryFeedback(.selection, trigger: favoriteIDs)
            .navigationTitle("Choose exercise")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find an exercise")
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        HStack(spacing: 12) {
            Button {
                selection = exercise.id
                dismiss()
            } label: {
                HStack {
                    Text(exercise.title).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if exercise.id == selection { Image(systemName: "checkmark").foregroundStyle(AppTheme.accent) }
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("exercise.\(exercise.id)")
            .accessibilityAddTraits(exercise.id == selection ? [.isSelected] : [])
            Button {
                var updated = favorites
                if updated.contains(exercise.id) { updated.remove(exercise.id) } else { updated.insert(exercise.id) }
                favoriteIDs = updated.sorted().joined(separator: ",")
            } label: {
                Image(systemName: favorites.contains(exercise.id) ? "star.fill" : "star")
                    .foregroundStyle(favorites.contains(exercise.id) ? AppTheme.accent : Color.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(favorites.contains(exercise.id) ? "Remove \(exercise.title) from favorites" : "Add \(exercise.title) to favorites")
            .accessibilityIdentifier("favorite.\(exercise.id)")
        }
    }
}

struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { SentTransferredFile($0.url) } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedMovie(url: dest)
        }
    }
}

struct SessionActionLabel: View {
    let title: String
    let symbol: String
    let primary: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize { Image(systemName: symbol).accessibilityHidden(true) }
            Text(title).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
        }
        .font(.headline)
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(12)
        .foregroundStyle(primary ? AppTheme.onAccent : Color.primary)
        .background(primary ? AppTheme.accent : Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
