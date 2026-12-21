import SwiftUI

struct DictionaryView: View {
    @EnvironmentObject private var coordinator: DictationCoordinator
    @State private var searchText = ""
    @State private var showingEditor = false
    @State private var editingEntry: DictionaryEntry?

    private var filteredEntries: [DictionaryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return coordinator.dictionaryEntries }
        return coordinator.dictionaryEntries.filter { entry in
            entry.term.localizedCaseInsensitiveContains(query)
                || entry.pronunciationHint.localizedCaseInsensitiveContains(query)
                || entry.note.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if coordinator.dictionaryEntries.isEmpty {
                    emptyStateView
                } else {
                    List {
                        Section {
                            ForEach(filteredEntries) { entry in
                                Button {
                                    editingEntry = entry
                                    showingEditor = true
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(entry.term)
                                                .font(.headline)
                                                .foregroundStyle(.primary)
                                            if !entry.pronunciationHint.isEmpty {
                                                Text(entry.pronunciationHint)
                                                    .font(.caption)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 2)
                                                    .background(Color.accentColor.opacity(0.12))
                                                    .foregroundStyle(Color.accentColor)
                                                    .clipShape(Capsule())
                                            }
                                        }
                                        if !entry.note.isEmpty {
                                            Text(entry.note)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                            .onDelete(perform: deleteFiltered)
                        } footer: {
                            Text("등록된 단어는 Gemini 프롬프트에 자동 포함되어 고유명사·전문용어·한영 혼용 정확도를 높여줍니다.")
                        }
                    }
                    .searchable(text: $searchText, prompt: "단어 또는 발음 힌트 검색")
                }
            }
            .navigationTitle("개인 사전")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingEntry = nil
                        showingEditor = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingEditor) {
                DictionaryEntryEditorSheet(entry: editingEntry) { term, hint, note in
                    if var existing = editingEntry {
                        existing.term = term
                        existing.pronunciationHint = hint
                        existing.note = note
                        coordinator.updateDictionaryEntry(existing)
                    } else {
                        coordinator.addDictionaryEntry(
                            term: term,
                            pronunciationHint: hint,
                            note: note
                        )
                    }
                }
            }
        }
    }

    private var emptyStateView: some View {
        ContentUnavailableView {
            Label("개인 사전이 비어 있습니다", systemImage: "text.book.closed")
        } description: {
            Text("자주 쓰는 이름, 회사명, 프로젝트명, 영어 개발 용어를 등록하면 받아쓰기 정확도가 크게 올라갑니다.")
        } actions: {
            Button("첫 단어 추가하기") {
                editingEntry = nil
                showingEditor = true
            }
            .buttonStyle(.borderedProminent)

            Button("샘플 개발/업무 용어 넣기") {
                addSampleEntries()
            }
            .buttonStyle(.bordered)
        }
    }

    private func deleteFiltered(at offsets: IndexSet) {
        let idsToDelete = Set(offsets.map { filteredEntries[$0].id })
        let actualIndices = IndexSet(
            coordinator.dictionaryEntries.enumerated()
                .filter { idsToDelete.contains($0.element.id) }
                .map(\.offset)
        )
        coordinator.deleteDictionaryEntries(at: actualIndices)
    }

    private func addSampleEntries() {
        let samples: [(String, String, String)] = [
            ("Typeless", "타입리스", "AI 음성 키보드 앱"),
            ("SwiftUI", "스위프트유아이", "Apple UI 프레임워크"),
            ("XcodeGen", "엑스코드젠", "YAML 기반 Xcode 프로젝트 생성기"),
            ("Gemini 2.5 Flash", "제미나이 플래시", "Google 멀티모달 AI 모델")
        ]
        for item in samples {
            coordinator.addDictionaryEntry(term: item.0, pronunciationHint: item.1, note: item.2)
        }
    }
}

private struct DictionaryEntryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let entry: DictionaryEntry?
    let onSave: (String, String, String) -> Void

    @State private var term: String = ""
    @State private var pronunciationHint: String = ""
    @State private var note: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("단어 정보") {
                    TextField("정확한 표기 (예: Kubernetes, 키움증권)", text: $term)
                    TextField("발음 / 별칭 힌트 (선택, 예: 쿠버네티스)", text: $pronunciationHint)
                    TextField("설명 / 문맥 (선택, 예: 컨테이너 오케스트레이션)", text: $note)
                }
            }
            .navigationTitle(entry == nil ? "단어 추가" : "단어 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        onSave(term, pronunciationHint, note)
                        dismiss()
                    }
                    .disabled(term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let entry {
                    term = entry.term
                    pronunciationHint = entry.pronunciationHint
                    note = entry.note
                }
            }
        }
    }
}
