import QtQuick
import Quickshell.Io
import "../themes"
import "../services"

Item {
    id: root

    // Phase 4 Productivity Dashboard — all seven widgets wrap WidgetContainer
    // on WlrLayer.Bottom with independent positions managed by LayoutStore.
    Clock {}
    Progress {}
    Pomodoro {}
    Todo {}
    StickyNotes {}
    Journal {}
    Calendar {}

    // Lightweight IPC endpoints for desktop shortcuts & scripted workflows:
    //   qs ipc call clock toggle24h|toggleSeconds|setTimezone <tz>|status
    IpcHandler {
        target: "clock"
        function toggle24h(): void { ClockStore.toggle24Hour(); }
        function toggleSeconds(): void { ClockStore.toggleSeconds(); }
        function setTimezone(tz: string): void { ClockStore.setTimezoneOverride(tz); }
        function status(): string {
            return JSON.stringify({
                loaded: ClockStore.loaded,
                use24Hour: ClockStore.use24Hour,
                showSeconds: ClockStore.showSeconds,
                timezoneOverride: ClockStore.timezoneOverride,
                timezoneLabel: ClockStore.detectTimezoneLabel(new Date())
            });
        }
    }

    //   qs ipc call pomodoro toggle|start|pause|resume|reset|status
    IpcHandler {
        target: "pomodoro"
        function start(): void { PomodoroStore.start(); }
        function pause(): void { PomodoroStore.pause(); }
        function resume(): void { PomodoroStore.resume(); }
        function toggle(): void { PomodoroStore.toggle(); }
        function reset(): void { PomodoroStore.reset(); }
        function setMode(mode: string): void { PomodoroStore.setMode(mode); }
        function status(): string {
            return JSON.stringify({
                mode: PomodoroStore.mode,
                running: PomodoroStore.running,
                paused: PomodoroStore.paused,
                remainingMs: Math.round(PomodoroStore.remainingMs),
                formatted: PomodoroStore.formattedRemaining(),
                completedFocusSessions: PomodoroStore.completedFocusSessions,
                lastNotificationTitle: PomodoroStore.lastNotificationTitle,
                timerRunning: PomodoroStore.tickTimer.running
            });
        }
    }

    IpcHandler {
        target: "todo"
        function add(title: string, dueDate: string): string {
            return TodoStore.addTask(title, dueDate);
        }
        function toggle(taskId: string): bool {
            return TodoStore.toggleTask(taskId);
        }
        function update(taskId: string, newTitle: string): bool {
            return TodoStore.updateTask(taskId, newTitle);
        }
        function remove(taskId: string): bool {
            return TodoStore.removeTask(taskId);
        }
        function status(): string {
            return JSON.stringify({
                loaded: TodoStore.loaded,
                corrupted: TodoStore.corrupted,
                todayKey: TodoStore.todayKey,
                totalCount: TodoStore.totalCount,
                completedCount: TodoStore.completedCount,
                todayTotalCount: TodoStore.todayTotalCount,
                todayCompletedCount: TodoStore.todayCompletedCount,
                todayProgressPercent: TodoStore.todayProgressPercent
            });
        }
    }

    IpcHandler {
        target: "notes"
        function add(title: string, content: string): string {
            return NotesStore.addNote(title, content, "accent");
        }
        function update(noteId: string, title: string, content: string): bool {
            return NotesStore.updateNote(noteId, title, content, undefined, true);
        }
        function remove(noteId: string): bool {
            return NotesStore.removeNote(noteId);
        }
        function flush(): void {
            NotesStore.flushSave();
        }
        function status(): string {
            return JSON.stringify({
                loaded: NotesStore.loaded,
                corrupted: NotesStore.corrupted,
                count: NotesStore.notes.length,
                selectedNoteId: NotesStore.selectedNoteId,
                dirty: NotesStore.dirty
            });
        }
    }

    IpcHandler {
        target: "journal"
        function selectDate(dateKey: string): bool {
            return JournalStore.selectDate(dateKey);
        }
        function setEntry(content: string, mood: string): void {
            JournalStore.setEntry(content, mood, true);
        }
        function flush(): void {
            JournalStore.flushSave();
        }
        // Privacy: never expose or log journal text content in status output
        function status(): string {
            return JSON.stringify({
                loaded: JournalStore.loaded,
                corrupted: JournalStore.corrupted,
                selectedDate: JournalStore.selectedDate,
                hasEntry: JournalStore.hasEntry,
                mood: JournalStore.mood,
                charCount: JournalStore.content.length,
                dirty: JournalStore.dirty
            });
        }
    }

    IpcHandler {
        target: "calendar"
        function refresh(): void {
            CalendarStore.refreshNow();
        }
        function reload(): void {
            CalendarStore.reloadFiles();
        }
        function eventsFor(dateKey: string): string {
            return JSON.stringify(CalendarStore.eventsForDate(dateKey));
        }
        function status(): string {
            return JSON.stringify({
                agendaLoaded: CalendarStore.agendaLoaded,
                hasCache: CalendarStore.hasCache,
                agendaCorrupted: CalendarStore.agendaCorrupted,
                eventCount: CalendarStore.events.length,
                syncState: CalendarStore.syncState,
                syncMessage: CalendarStore.syncMessage
            });
        }
    }

    IpcHandler {
        target: "theme"
        function reload(): void {
            Theme.reloadTheme();
        }
        function status(): string {
            return JSON.stringify({
                path: Theme.matugenThemePath,
                matugenLoaded: Theme.matugenLoaded,
                background: String(Theme.background),
                surface: String(Theme.surface),
                text: String(Theme.text),
                accent: String(Theme.accent),
                border: String(Theme.border),
                lastThemeError: Theme.lastThemeError
            });
        }
    }
}
