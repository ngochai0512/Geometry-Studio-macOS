// Undo history: checkpoints, snapshots and the undo manager bridge.


import Foundation

extension SketchModel {

    /// Records the state before a change and registers its inverse, named `action` in menus.
    /// `coalescing` folds continuous edits into the step that started them while the same key
    /// keeps arriving within 1.2 seconds; a group already open is left alone.
    func checkpoint(_ action: String = Strings.Undo.defaultAction, coalescing key: String? = nil) {
        guard !openGroup else {
            return
        }
        if let key, key == lastCoalescingKey,
           Date().timeIntervalSince(lastCheckpointAt) < 1.2 {
            // Keep extending while the edit continues; a pause starts a step.
            lastCheckpointAt = Date()
            return
        }
        registerUndo(action: action, snapshot: Snapshot(objects: objects, selection: selection, marks: marks, customTools: customTools))
        lastCoalescingKey = key
        lastCheckpointAt = Date()
    }

    /// Runs a multi-step change as one undoable action, or simply runs it inside an open group.
    /// Takes a snapshot, suppresses nested checkpoints, and registers the inverse only when
    /// objects, selection or marks changed.
    func perform(_ action: String, _ body: () -> Void) {
        // Join a group that is already open.
        guard !openGroup else {
            body()
            return
        }
        // Snapshot, then run the body without nested checkpoints.
        let before = Snapshot(objects: objects, selection: selection, marks: marks, customTools: customTools)
        openGroup = true
        body()
        openGroup = false
        // Register only an actual change.
        guard before.objects != objects || before.selection != selection
            || before.marks != marks || before.customTools != customTools else {
            return
        }
        registerUndo(action: action, snapshot: before)
    }

    /// Registers the inverse of a change about to be made, each registration as its own
    /// top-level group so one ⌘Z takes back one step.
    /// Drops the redo entries the new step invalidates.
    func registerUndo(action: String, snapshot: Snapshot) {
        guard let undoManager else {
            return
        }
        // Register the inverse with the undo manager as one group.
        MainActor.assumeIsolated {
            undoManager.beginUndoGrouping()
            undoManager.registerUndo(withTarget: self) { model in
                model.restore(snapshot, action: action)
            }
            undoManager.setActionName(action)
            undoManager.endUndoGrouping()
        }
        // Drop the redo entries this new step invalidates.
        if undoHistoryIndex < undoHistory.count {
            undoHistory.removeSubrange(undoHistoryIndex...)
        }
        undoHistory.append(UndoHistoryEntry(name: action))
        undoHistoryIndex = undoHistory.count
        lastCoalescingKey = nil
        lastCheckpointAt = Date()
        scheduleUndoRefresh()
    }

    /// Applies a snapshot and registers its inverse, so undo and redo can swap back.
    /// `NSUndoManager` routes that inverse to the redo stack while undoing and to the undo
    /// stack while redoing; the history index follows the same direction.
    func restore(_ snapshot: Snapshot, action: String) {
        guard let undoManager else {
            return
        }
        // Capture the state being replaced.
        let current = Snapshot(objects: objects, selection: selection, marks: marks, customTools: customTools)
        objects = snapshot.objects
        selection = snapshot.selection
        marks = snapshot.marks
        customTools = snapshot.customTools
        smartGuides = []
        lastCoalescingKey = nil
        // Move the history index and register the inverse.
        MainActor.assumeIsolated {
            if undoManager.isUndoing {
                undoHistoryIndex = max(0, undoHistoryIndex - 1)
            } else if undoManager.isRedoing {
                undoHistoryIndex = min(undoHistory.count, undoHistoryIndex + 1)
            }
            undoManager.registerUndo(withTarget: self) { model in
                model.restore(current, action: action)
            }
            undoManager.setActionName(action)
            statusMessage = undoManager.isUndoing
                ? Strings.Status.undoAction(action)
                : Strings.Status.redoAction(action)
        }
        // Refresh the views that show undo state.
        scheduleUndoRefresh()
    }

    /// Clears the coalescing state between edits, so a document swap or recovery does not
    /// continue a step that belonged to the previous document.
    func resetTransientEditingState() {
        openGroup = false
        lastCoalescingKey = nil
    }

    /// Starts a fresh undo history for a newly loaded document.
    /// Clears the manager's actions and the history list, because snapshots hold
    /// the sketch's objects, marks, tools and selection, and undoing across a
    /// swap would point the window at the wrong file.
    func resetHistory() {
        if let undoManager {
            MainActor.assumeIsolated {
                undoManager.removeAllActions()
            }
        }
        undoHistory.removeAll()
        undoHistoryIndex = 0
        resetTransientEditingState()
        scheduleUndoRefresh()
    }

    /// Undoes the most recent step and drops any guides on screen.
    /// Does nothing when the manager has nothing to undo.
    func undo() {
        guard let undoManager, undoManager.canUndo else {
            return
        }
        MainActor.assumeIsolated {
            undoManager.undo()
        }
        clearSmartGuides()
    }

    /// Redoes the most recently undone step and drops any guides on screen.
    /// Does nothing when the manager has nothing to redo.
    func redo() {
        guard let undoManager, undoManager.canRedo else {
            return
        }
        MainActor.assumeIsolated {
            undoManager.redo()
        }
        clearSmartGuides()
    }

    /// Walks the undo stack until the history panel's chosen step is current, undoing or
    /// redoing as needed and clamping the index to the history bounds.
    func travelHistory(to index: Int) {
        let target = min(max(index, 0), undoHistory.count)
        while undoHistoryIndex > target, canUndo {
            undo()
        }
        while undoHistoryIndex < target, canRedo {
            redo()
        }
    }

    /// Subscribes to the manager's undo and redo notifications, removing earlier observers
    /// first so a manager swap does not stack them.
    /// Undo state lives in `NSUndoManager`, so views that show it re-render from these callbacks.
    func observeUndoState(of manager: UndoManager) {
        for observer in undoObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        let names: [Notification.Name] = [
            .NSUndoManagerDidUndoChange,
            .NSUndoManagerDidRedoChange
        ]
        undoObservers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: manager, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.scheduleUndoRefresh()
                }
            }
        }
    }

    /// Requests one undo-state refresh on the next main-actor turn.
    /// Notifications can fire mid-update, where publishing is undefined, so a flag defers and
    /// coalesces the burst a single edit produces before bumping `undoRevision`.
    func scheduleUndoRefresh() {
        guard !undoRefreshPending else {
            return
        }
        undoRefreshPending = true
        Task { @MainActor [weak self] in
            guard let self else {
                return
            }
            undoRefreshPending = false
            undoRevision &+= 1
        }
    }

    var canUndo: Bool {
        _ = undoRevision
        guard let undoManager else {
            return false
        }
        return MainActor.assumeIsolated {
            undoManager.canUndo
        }
    }

    var canRedo: Bool {
        _ = undoRevision
        guard let undoManager else {
            return false
        }
        return MainActor.assumeIsolated {
            undoManager.canRedo
        }
    }

    /// The action ⌘Z would take back, for menu titles and status text.
    var undoActionName: String? {
        _ = undoRevision
        guard let undoManager else {
            return nil
        }
        let name = MainActor.assumeIsolated {
            undoManager.undoActionName
        }
        return name.isEmpty ? nil : name
    }

    var redoActionName: String? {
        _ = undoRevision
        guard let undoManager else {
            return nil
        }
        let name = MainActor.assumeIsolated {
            undoManager.redoActionName
        }
        return name.isEmpty ? nil : name
    }
}
