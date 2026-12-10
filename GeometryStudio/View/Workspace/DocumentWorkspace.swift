// Connects a document to its model and focused values.

import SwiftUI

struct DocumentWorkspace: View {
    var document: SketchFileDocument
    @State private var model: SketchModel
    @SceneStorage("inspectorVisible") private var storedInspectorVisible = true
    @Environment(\.undoManager) private var windowUndoManager

    /// Creates the workspace for one document, building the model once from
    /// `document.sketch` and keeping it in `@State` for the window's lifetime.
    init(document: SketchFileDocument) {
        self.document = document
        _model = State(initialValue: SketchModel(document: document.sketch))
    }

    var body: some View {
        ContentView(model: model)
            .frame(minWidth: 900, minHeight: 620)
            .focusedSceneValue(\.sketchModel, model)
            .onAppear {
                // The window's undo manager is the only undo stack; Edit > Undo
                // and the document's edited state both read it.
                model.undoManager = windowUndoManager
                // Scene storage carries the panel state across launches.
                model.inspectorVisible = storedInspectorVisible
            }
            .onChange(of: model.inspectorVisible) { _, visible in
                storedInspectorVisible = visible
            }
            .onChange(of: model.document) { _, newValue in
                if document.sketch != newValue {
                    document.sketch = newValue
                }
            }
            .onChange(of: document.sketch) { _, newValue in
                if model.document != newValue {
                    model.adopt(newValue)
                }
            }
            .alert(
                "Recovered Damaged Sketch",
                isPresented: recoveryNotePresented,
                presenting: document.recoveryNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.recoveryNote = nil
                }
            } message: { note in
                Text(note)
            }
            .alert(
                "Imported Sketch",
                isPresented: importNotePresented,
                presenting: document.importNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.importNote = nil
                }
            } message: { note in
                Text(note)
            }
            .alert(
                "Sketch Checked",
                isPresented: repairNotePresented,
                presenting: document.repairNote
            ) { _ in
                Button("OK", role: .cancel) {
                    document.repairNote = nil
                }
            } message: { note in
                Text(note)
            }
    }

    private var recoveryNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.recoveryNote != nil
            },
            set: { value in
                if !value {
                    document.recoveryNote = nil
                }
            }
        )
    }

    private var importNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.importNote != nil
            },
            set: { value in
                if !value {
                    document.importNote = nil
                }
            }
        )
    }

    private var repairNotePresented: Binding<Bool> {
        Binding(
            get: {
                document.repairNote != nil
            },
            set: { value in
                if !value {
                    document.repairNote = nil
                }
            }
        )
    }
}

#Preview("Document") {
    DocumentWorkspace(document: SketchFileDocument(sketch: SketchModel.sample().document))
        .frame(width: 1100, height: 760)
}
