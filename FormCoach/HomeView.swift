import PhotosUI
import SwiftUI

struct HomeView: View {
    @AppStorage("exerciseID") private var exerciseID = Exercise.squat.id
    @AppStorage("frontCamera") private var frontCamera = false
    @State private var search = ""
    @State private var searchPresented = false
    @State private var pickedVideo: PhotosPickerItem?
    @State private var importedURL: URL?
    @State private var loadingVideo = false
    @State private var session: SessionConfig?
    @State private var error: String?
    @State private var showSettings = false

    private var exercise: Exercise { Exercise.all.first { $0.id == exerciseID } ?? .squat }
    private var matches: [Exercise] {
        Exercise.all.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.group.localizedCaseInsensitiveContains(search) }
    }
    private var groups: [String] { matches.reduce(into: []) { if !$0.contains($1.group) { $0.append($1.group) } } }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.self) { group in
                    Section(group) {
                        ForEach(matches.filter { $0.group == group }) { ex in
                            Button { exerciseID = ex.id; searchPresented = false; search = "" } label: {
                                HStack {
                                    Text(ex.title).foregroundStyle(.primary)
                                    Spacer()
                                    if ex.id == exerciseID {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Form Coach")
            .searchable(text: $search, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find an exercise")
            .overlay { if matches.isEmpty { ContentUnavailableView.search(text: search) } }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { HistoryView() } label: { Image(systemName: "clock.arrow.circlepath") }
                        .accessibilityLabel("Saved sets")
                }
                ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
                }
            }
            .safeAreaInset(edge: .bottom) { controls }
            .onChange(of: pickedVideo) { _, item in
                guard let item else { return }
                loadingVideo = true
                let selectedExercise = exercise
                Task {
                    defer { loadingVideo = false; pickedVideo = nil }
                    do {
                        if let movie = try await item.loadTransferable(type: PickedMovie.self) {
                            // Let the photo picker finish dismissing, or the cover lays out without safe areas.
                            try? await Task.sleep(for: .milliseconds(700))
                            importedURL = movie.url
                            session = SessionConfig(exercise: selectedExercise, source: .video(movie.url))
                        } else {
                            self.error = "Cannot load this video."
                        }
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
            .alert("Couldn't load video", isPresented: .constant(error != nil)) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
            .fullScreenCover(item: $session, onDismiss: {
                if let importedURL { try? FileManager.default.removeItem(at: importedURL) }
                importedURL = nil
            }) { config in
                SessionView(config: config)
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Text(exercise.setupTip).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Picker("Camera", selection: $frontCamera) {
                Text("Back camera").tag(false)
                Text("Front camera").tag(true)
            }
            .pickerStyle(.segmented)

            Button {
                session = SessionConfig(exercise: exercise, source: .camera(front: frontCamera))
            } label: {
                Label("Open camera · \(exercise.title)", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent).tint(.green)
            .disabled(loadingVideo)

            PhotosPicker(selection: $pickedVideo, matching: .videos) {
                Label(loadingVideo ? "Loading video…" : "Analyze a video", systemImage: "film")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .disabled(loadingVideo)
        }
        .controlSize(.large)
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
        .background(.bar)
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
