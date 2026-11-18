import SwiftUI
import MinglezyCore

struct ContentView: View {
    @StateObject private var navigationManager = NavigationManager()
    @StateObject private var folderViewModel = FolderViewModel()
    @StateObject private var noteViewModel = NoteViewModel()
    @StateObject private var taskViewModel = TaskViewModel()
    
    @StateObject private var noteDetailViewModel = NoteDetailViewModel()
    @StateObject private var taskDetailViewModel = TaskDetailViewModel()
    
    var body: some View {
        NavigationSplitView {
            SidebarView()
        } content: {
            Group {
                switch navigationManager.selectedModule {
                case .folders:
                    FolderListView(viewModel: folderViewModel)
                case .notes:
                    NoteListView(viewModel: noteViewModel)
                case .tasks:
                    TaskListView(viewModel: taskViewModel)
                case .search:
                    Text("Recherche")
                case nil:
                    Text("Sélectionnez un module")
                }
            }
            .navigationTitle(navigationManager.selectedModule?.rawValue ?? "Minglezy")
        } detail: {
            DetailViewContainer()
                .environmentObject(navigationManager)
                .environmentObject(noteDetailViewModel)
                .environmentObject(taskDetailViewModel)
        }
        .environmentObject(navigationManager)
        .environmentObject(noteDetailViewModel)
        .environmentObject(taskDetailViewModel)
        .task {
            await folderViewModel.fetchFolders()
            await noteViewModel.fetchNotes()
            await taskViewModel.fetchTasks()
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var navigationManager: NavigationManager
    
    var body: some View {
        List(MinglezyModule.allCases, selection: $navigationManager.selectedModule) { module in
            NavigationLink(value: module) {
                Label(module.rawValue, systemImage: module.icon)
            }
        }
        .navigationTitle("Minglezy")
    }
}

struct FolderListView: View {
    @ObservedObject var viewModel: FolderViewModel
    @EnvironmentObject var navigationManager: NavigationManager
    
    var body: some View {
        List(viewModel.folders) { folder in
            Button(folder.name) {
                navigationManager.selectedItem = .folder(folder.id)
            }
        }
        .navigationTitle("Dossiers")
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            }
        }
    }
}

struct NoteListView: View {
    @ObservedObject var viewModel: NoteViewModel
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var noteDetailViewModel: NoteDetailViewModel
    
    var body: some View {
        List(viewModel.notes) { note in
            Button(note.title) {
                navigationManager.selectedItem = .note(note.id)
                Task {
                    await noteDetailViewModel.fetchNote(id: note.id)
                }
            }
        }
        .navigationTitle("Notes")
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            }
        }
    }
}

struct TaskListView: View {
    @ObservedObject var viewModel: TaskViewModel
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var taskDetailViewModel: TaskDetailViewModel
    
    var body: some View {
        List(viewModel.tasks) { task in
            Button(task.title) {
                navigationManager.selectedItem = .task(task.id)
                Task {
                    await taskDetailViewModel.fetchTask(id: task.id)
                }
            }
        }
        .navigationTitle("Tâches")
        .overlay {
            if viewModel.isLoading {
                ProgressView()
            }
        }
    }
}

struct DetailViewContainer: View {
    @EnvironmentObject var navigationManager: NavigationManager
    @EnvironmentObject var noteDetailViewModel: NoteDetailViewModel
    @EnvironmentObject var taskDetailViewModel: TaskDetailViewModel
    
    var body: some View {
        Group {
            switch navigationManager.selectedItem {
            case .folder(let id):
                Text("Détail du Dossier: \(id)")
            case .note:
                NoteDetailView(viewModel: noteDetailViewModel)
            case .task:
                TaskDetailView(viewModel: taskDetailViewModel)
            case nil, .some(.none):
                Text("Sélectionnez un élément dans la liste")
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle("Détail")
    }
}
