# 창별 작업표시줄 단추 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Windows 11의 "작업 표시줄 단추 합치기(항상 / 작업 표시줄이 꽉 찼을 때 / 안 함)"처럼, 합치지 않을 때는 창마다 단추를 따로 보여 줍니다.

**Architecture:** 앱 단위 `TaskbarItem` 목록은 지금처럼 만들고, TaskbarCore의 순수 함수가 이를 창 단위 단추로 나눕니다. 패널 컨트롤러가 설정과 남은 폭으로 합칠지 정한 뒤 나눈 목록이나 합친 목록을 배치에 넘깁니다. 앱을 가리키는 동작(실행, 고정, 아이콘, pid, 드래그)은 단추 `id`가 아니라 새 `appID`를 씁니다.

**Tech Stack:** Swift 6, AppKit + SwiftUI, Swift Testing(`swift test --package-path Packages/TaskbarCore`), 서명 빌드 `scripts/build-signed.sh Release`(Local Envs 프로필 `apple-signing`).

**Spec:** 이 문서의 "의도"와 사용자가 보낸 Windows 11 화면(2026-12-16 대화).

## 의도

- **Why:** 사용자는 Windows 11 작업표시줄과 똑같이 쓰고 싶다. 지금은 앱마다 단추 하나라 창이 여러 개인 앱(Chrome 등)을 창 단위로 고를 수 없다.
- **확정한 동작 (사용자 확인):**
  - 설정 "창 제목 표시"(켜기/끄기)를 "작업표시줄 단추 합치기: 항상 / 작업표시줄이 꽉 찼을 때 / 안 함"으로 바꾼다.
  - 합치지 않으면 창마다 단추가 따로 있고, 같은 앱의 단추는 붙어 있다.
  - 막대(밑줄)는 단추 가운데가 아니라 아이콘 밑에 있고, 창 단추마다 따로 있다.
  - 창 단추에 포인터를 올리면 그 앱의 모든 창 미리보기가 함께 나온다.
  - "작업표시줄이 꽉 찼을 때"는 ① 같은 앱 창을 합치고 레이블은 남기며 ② 그래도 모자라면 레이블을 숨긴다.
  - "안 함"에서 꽉 차면 단추가 모두 같은 너비가 되고, 제목은 "…" 없이 잘린다. 맨 앞 창이라도 더 넓어지지 않는다.
- **Out of scope:** 창 단추 전용 우클릭 메뉴(지금 앱 메뉴를 그대로 씀), 창을 다른 앱 묶음으로 끌기, 창 단추마다 다른 배지, Windows의 점프 목록.

## Global Constraints

- 주석은 지금 코드만 설명한다. 이력·이유는 커밋 본문에 쓴다.
- UI는 WCAG 2.2 AA를 지킨다(키보드 조작, VoiceOver 이름, 대비).
- 커밋 작성자 fhdufhdu, 메시지 끝 `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. 커밋 diff에 회사 이메일이 없어야 한다.
- 오래 걸리는 명령은 사용자 CLAUDE.md의 live-logs 블록으로 실행한다.
- 저장된 설정의 `showLabels` 값을 읽어 새 설정으로 옮긴다: `false` → 항상, `true` → 안 함. 새 키가 있으면 새 키가 이긴다. 새로 설치하면 기본값은 안 함.

## Review Focus

1. **창 단추 순서가 흔들림:** 포커스를 바꿔도 같은 앱 창 단추의 순서가 바뀌지 않아야 한다(창이 처음 보인 순서). → Task 2 테스트 `windowButtonsKeepFirstSeenOrder`.
2. **"꽉 찼을 때" 깜빡임:** 창 제목 길이가 조금 바뀔 때 합침/나눔이 오가지 않아야 한다(작은 단추처럼 단추 하나 폭 여유). → Task 3 테스트 `combineHysteresis`.
3. **같은 앱 창 단추 사이를 옮겨 갈 때 미리보기:** 미리보기가 닫혔다 다시 열리지 않고, 기준 단추만 바뀌어야 한다. → Task 5 화면 확인 항목.
4. **클릭 최소화 기억:** 창 단추를 눌러 최소화한 뒤 다시 누르면 그 창이 돌아와야 한다(단추 `id` 기준). → Task 4 화면 확인 항목.
5. **드래그:** 창 단추를 끌면 그 앱 묶음 전체가 함께 옮겨지고, 고정 목록은 앱 `appID`로 바뀐다. → Task 4 테스트 없음(앱 코드), 화면 확인 항목.

---

### Task 1: 합치기 설정

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarSettings.swift`
- Modify: `App/UI/SettingsView.swift:53`
- Test: `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarSettingsTests.swift`

**Interfaces:**
- Produces: `public enum CombineButtons: String, Codable, Sendable { case always, whenFull, never }`, `TaskbarSettings.combineButtons: CombineButtons`(기본 `.never`). `showLabels` 속성은 지운다.

- [x] 실패하는 테스트: `combineDefaultsToNever`, `legacyShowLabelsFalseMapsToAlways`(JSON `{"showLabels":false}` → `.always`), `legacyShowLabelsTrueMapsToNever`, `newKeyWinsOverLegacy`(`{"showLabels":false,"combineButtons":"never"}` → `.never`), 인코딩 왕복.
- [x] 구현: 디코딩에서 `combineButtons`가 없으면 `showLabels`를 읽어 옮긴다. 인코딩은 `combineButtons`만 쓴다.
- [x] `SettingsView`의 토글을 `Picker("작업표시줄 단추 합치기")`로 바꾼다. 항목 이름: "항상", "작업표시줄이 꽉 찼을 때", "안 함".
- [x] 테스트 통과 확인(컴파일 오류는 Task 3에서 `showLabels` 쓰는 곳을 고치며 함께 해결해도 된다. 그때는 Task 1과 3을 한 커밋으로 묶는다).
- [x] 커밋 `feat : 작업표시줄 단추 합치기 설정을 추가한다`

### Task 2: 창 단추로 나누기

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarItems.swift`
- Test: `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarItemsTests.swift`

**Interfaces:**
- Produces:
  - `TaskbarItem.appID: String`(앱 단추면 `id`와 같음), `TaskbarItem.windowID: String?`(창 단추일 때만). init에 기본값 있는 매개변수로 추가해 기존 호출을 깨지 않는다.
  - `TaskbarItems.splitByWindow(_ items: [TaskbarItem], windowOrder: [String: [String]]) -> [TaskbarItem]`. `windowOrder[appID]`는 창이 처음 보인 순서의 창 `id` 목록이다.
- 규칙:
  - 창이 2개 이상이든 1개든, 창이 있는 실행 중 앱은 창마다 단추 하나: `id = "\(appID)#\(windowID)"`, `windows = [그 창]`, `label` = 창 제목(공백뿐이면 앱 이름), `isFrontmost = 앱.isFrontmost && 창.isFocused`.
  - 창 없는 앱, 실행 중이 아닌 고정 앱은 그대로 한 단추.
  - 배지는 앱의 첫 창 단추에만, 주의 표시(`needsAttention`)는 모든 창 단추에.
  - 순서: 앱 순서는 그대로, 앱 안에서는 `windowOrder` 순서, 거기 없는 창은 뒤에 원래 순서로.

- [x] 실패하는 테스트: `splitsRunningAppPerWindow`, `windowButtonLabelIsWindowTitle`, `emptyTitleFallsBackToAppName`, `onlyFocusedWindowOfFrontAppIsFrontmost`, `appWithoutWindowsStaysSingle`, `pinnedNotRunningStaysSingle`, `badgeOnFirstWindowOnly`, `attentionOnAllWindows`, `windowButtonsKeepFirstSeenOrder`, `unknownWindowsGoLast`, `appIDKeptOnWindowButtons`.
- [x] 구현 → 통과 확인 → 커밋 `feat : 앱 단추를 창 단추로 나누는 함수를 추가한다`

### Task 3: 배치 — 같은 너비로 자르기와 합치기 결정

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarLayout.swift`
- Create: `Packages/TaskbarCore/Sources/TaskbarCore/CombineDecision.swift`
- Test: `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarLayoutTests.swift`, `.../CombineDecisionTests.swift`

**Interfaces:**
- Produces:
  - `LayoutInput.showLabels: Bool`(설정에서 읽던 값을 입력으로 받음). `LayoutInput.focusedIndex`와 맨 앞 단추 예외는 지운다.
  - `TaskbarLayout.fullWidth(labelWidths:pinnedCount:showLabels:sizeClass:) -> CGFloat`와 `TaskbarLayout.availableWidth(barWidth:sizeClass:) -> CGFloat`를 공개해 합치기 결정이 쓰게 한다.
  - `enum CombineDecision { static func shouldCombine(mode: CombineButtons, splitWidth: CGFloat, available: CGFloat, previouslyCombined: Bool, margin: CGFloat) -> Bool }`. `always` → true, `never` → false, `whenFull` → 나눈 단추의 원래 폭 합이 `available`을 넘으면 true. 직전에 합쳤으면 `margin`(기본 단추 최소 폭)만큼 여유가 있어야 나눈다.
- 자르기 규칙: 넓은 단추부터 깎아 줄어든 단추끼리 같은 폭(지금의 `equalCap`), 맨 앞 예외 없음. 최소 폭에서 멈추고, 그래도 넘치면 지금처럼 레이블을 숨긴다.

- [x] 테스트 수정·추가: `focusedButtonKeepsFullWidth`, `focusedButtonShrinksOnlyWhenOthersAtFloor`, `focusedButtonIgnoredWhenLabelsFit`를 지우고 `frontmostButtonIsNotWider`(맨 앞이어도 같은 폭)를 넣는다. `CombineDecisionTests`: `alwaysCombines`, `neverSplits`, `whenFullSplitsWhenFits`, `whenFullCombinesWhenOverflowing`, `combineHysteresis`.
- [x] 구현 → 통과 확인 → 커밋 `feat : 꽉 찬 작업표시줄의 단추를 같은 너비로 줄이고 합치기를 정한다`

### Task 4: 앱 쪽 연결 — 창 순서, 목록 결정, 앱 단위 동작

**Files:**
- Modify: `App/Store/TaskbarStore.swift`, `App/UI/TaskbarPanelController.swift`, `App/UI/TaskbarView.swift`(드래그·메뉴·활성화), `App/UI/ContextMenuEntries.swift`, `App/UI/CatOverlayController.swift:234`

**Interfaces:**
- Consumes: Task 1~3 전부.
- Produces: `TaskbarStore.windowOrder: [String: [String]]`(창이 처음 보인 순서를 앱별로 쌓고, 사라진 창은 뺀다), `TaskbarStore.appItem(for button: TaskbarItem, on screen: NSScreen) -> TaskbarItem?`(창 단추가 속한 앱 단추).
- 할 일:
  - `TaskbarPanelController.refresh()`: 화면마다 합친 목록(`store.items(for:)`)과 나눈 목록(`splitByWindow`)을 만들고 `CombineDecision`으로 고른 뒤, 합쳤으면 `showLabels: false`로 배치한다. 화면별 직전 결정을 `sizeClasses`처럼 저장한다.
  - 앱을 가리키는 곳은 `appID`를 쓴다: `pids(for:)`, `icon(for:)`, `appURL`, 실행(`AppActions.launch`), 고정·고정 해제, `dropOnPins`, 고양이 아이콘 위치(`CatOverlayController`), `onItemClick`.
  - 클릭은 단추 그대로 `ClickAction`에 넘긴다(창 단추는 창 하나라 그 창만 앞으로·최소화·복원). `minimizedByClick` 키는 단추 `id`.
  - 드래그: 끄는 단추의 `appID`로 고정 목록을 옮기고, 놓을 자리 계산은 앱 묶음 경계 기준으로 한다.
  - 우클릭 메뉴는 `appItem(for:)`로 앱 메뉴를 연다.
- [x] 빌드 통과, 기존 테스트 통과.
- [x] 화면 확인: 창 2개짜리 시험 앱에서 단추 2개, 각 단추 클릭이 그 창만 앞으로/최소화, 최소화한 창 단추를 다시 누르면 복원, 단추를 끌면 묶음이 함께 이동.
- [x] 커밋 `feat : 합치지 않을 때 창마다 작업표시줄 단추를 보여 준다`

### Task 5: 단추 모양과 미리보기

**Files:**
- Modify: `App/UI/TaskbarButtonView.swift`, `App/UI/TaskbarView.swift`(hoverHandler), `App/UI/WindowsFlyoutModel.swift`(필요하면), `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarItemAccessibility.swift`

- 할 일:
  - 막대: 레이블이 보이면 아이콘 가운데 아래, 아니면 단추 가운데 아래. 막대 폭·색 규칙은 지금 그대로.
  - 레이블: "…" 대신 잘라 낸다(`lineLimit(1)`, 가로 고정 크기 글자를 남은 폭에 `clipped()`).
  - 미리보기: 창 단추에 포인터를 올리면 `appItem(for:)`의 모든 창을 보여 준다. 플라이아웃 owner는 `appID` 기준으로 해서 같은 앱 단추 사이를 옮겨도 닫히지 않게 하고, 기준 위치만 지금 단추로 옮긴다.
  - 손쉬운 사용 이름: 창 단추는 "앱 이름, 창 제목"(+ 맨 앞, 배지 등 지금 규칙). 테스트 `windowButtonAccessibilityLabel`.
- [x] 테스트 → 구현 → 통과, 빌드.
- [x] 화면 확인: 막대가 아이콘 밑, 꽉 찰 때 같은 폭에 "…" 없음, 같은 앱 단추 사이 이동 시 미리보기 유지.
- [x] 커밋 `feat : 창 단추의 막대를 아이콘 밑에 두고 앱의 창 미리보기를 함께 보여 준다`

### Task 6: 문서와 디자인 카탈로그

**Files:**
- Modify: `README.md`(설정 표, 클릭 규칙), `design/project/README.md:39`, `design/project/components/Taskbar/README.md:11`, `design/project/components/TaskbarButton/README.md`(막대 위치, 레이블 자르기), `docs/checklist.md`, `design/project/design-system.json`(lastChange)
- 디자인 카탈로그 아티팩트 `9b343072-2f80-4f0d-8825-84e592596d1b`의 같은 파일을 `publish_files`(mode patch)로 올린다. 올리기 전에 `read_file`로 저장소 사본과 같은지 확인하고, 인덱스는 마지막에 올린다.
- [x] 문서 수정 → 카탈로그 반영 → 커밋 `docs : 창별 단추와 합치기 설정을 문서에 반영한다`

### Task 7: 최종 확인

- [x] `swift test --package-path Packages/TaskbarCore` 전부 통과.
- [x] 서명 빌드 → `/Applications/Taskbar.app` 교체 → 실행.
- [x] 세 설정을 임시 덮어쓰기(`--args -settings`)로 각각 띄워 화면 캡처: 항상(앱마다 아이콘), 꽉 찼을 때(넉넉하면 나눔, 꽉 차면 합침), 안 함(꽉 차면 같은 폭·잘림). 저장된 설정은 바꾸지 않는다.
- [x] 최종 리뷰(opus)로 전체 diff 검토.
