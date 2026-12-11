# 작업표시줄 고양이 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 주 화면 작업표시줄 위를 1~5마리의 픽셀아트 고양이가 돌아다니며 아이콘에 올라가고, 빈 휴지통에서 자고, 가끔 클릭한 아이콘으로 우다다 달려오게 합니다.

**Architecture:** 고양이의 판단과 움직임은 `TaskbarCore`의 순수 시뮬레이션(`CatSim`)에 두고 Swift Testing으로 검증합니다. 털 색 변환도 `TaskbarCore`의 `CatPalette`가 RGBA 바이트를 받아 처리합니다. 앱 타깃은 작업표시줄 패널 위에 클릭이 통과하는 투명 패널을 하나 띄우고, 매 프레임 `CatSim.step`을 불러 그 결과를 그립니다.

**Tech Stack:** Swift 6, SwiftUI(`TimelineView`, `Canvas`), AppKit(`NSPanel`), Swift Testing, XcodeGen

**Spec:** `docs/superpowers/specs/2026-12-11-taskbar-cats.md`

## Global Constraints

- 사용자에게 보이는 문구와 코드 주석은 한국어 합니다체로 씁니다. 주석은 현재 코드 상태만 설명하고 변경 이력이나 이유는 쓰지 않습니다.
- WCAG 2.2 AA를 지킵니다. 동작 줄이기(`Theme.reduceMotion`)가 켜지면 걷기, 점프, 달리기, 우다다가 없습니다.
- 원본 시트: `App/Resources/Cats/kitty-brown-sheet.png` (48×48, 16×16 프레임 3×3, 행 0 대기·걷기, 행 1 앉기, 행 2 자기). 고양이는 왼쪽을 보고 그려져 있습니다.
- 털 색 순서와 기준점은 `docs/superpowers/specs/2026-12-11-cat-recolor-reference.swift`의 `variants` 값을 그대로 씁니다. 순서: brown, ginger, gray, black, white, cream. 밝기(0.299R+0.587G+0.114B) 40 이하는 바꾸지 않고, black만 그 색을 `#F2C94C`로 바꿉니다.
- 설정: `catsEnabled` 기본 false, `catCount` 기본 2, 1...5로 고정합니다.
- 우다다 확률은 0.05입니다.
- 고양이 1픽셀 = 1pt, 프레임 크기 16pt입니다.
- 시뮬레이션 갱신은 초당 30번, 스프라이트 프레임 전환은 초당 8번(달리기는 16번)입니다.
- 사용자 마우스와 키보드를 움직이거나 입력을 흉내 내지 않습니다. 앱 확인은 `screencapture -R`로 작업표시줄 영역만 찍어 봅니다.
- 빌드: `le run apple-signing -- scripts/build-signed.sh Release`. 실행: `pkill -x Taskbar; sleep 1; open build/Build/Products/Release/Taskbar.app`. 테스트: `swift test --package-path Packages/TaskbarCore`.

## Review Focus

- 고양이가 올라가 있던 아이콘이 사라지거나 자리가 바뀌면, 고양이는 허공에 떠 있지 않고 바닥으로 떨어집니다. (Task 3 `catOnRemovedIconFalls`)
- 막대 폭이 줄어(화면 해상도 변경) 고양이가 막대 밖에 있으면 막대 안으로 들어옵니다. (Task 3 `catsStayInsideBar`)
- 휴지통에 고양이가 들어가 있을 때 마릿수를 줄여 그 고양이가 사라지면, 다른 고양이가 대신 들어갈 수 있습니다. 휴지통 안 고양이는 항상 최대 한 마리입니다. (Task 3 `atMostOneCatInTrash`)
- 우다다 중에 또 클릭하면 목표 아이콘만 새 아이콘으로 바뀌고 고양이가 늘지 않습니다. (Task 3 `zoomiesRetarget`)
- 고양이를 꺼 둔 동안에는 패널도 타이머도 없어서 CPU를 쓰지 않습니다. (Task 4 수동 확인)

---

### Task 1: 털 색 변환과 출처 표기

**Files:**
- Create: `Packages/TaskbarCore/Sources/TaskbarCore/CatPalette.swift`
- Create: `Packages/TaskbarCore/Tests/TaskbarCoreTests/CatPaletteTests.swift`
- Create: `CREDITS.md`
- Existing asset: `App/Resources/Cats/kitty-brown-sheet.png`

**Interfaces:**
- Produces:
  - `public enum CatCoat: Int, CaseIterable, Sendable { case brown, ginger, gray, black, white, cream }`. `allCases` 순서가 배정 순서입니다.
  - `public enum CatPalette { public static func recolor(_ rgba: [UInt8], to coat: CatCoat) -> [UInt8] }`. 입력은 행 우선 RGBA8 바이트이고, 같은 길이를 돌려줍니다.

- [ ] **Step 1: 테스트 작성** — `CatPaletteTests`
  - `brownIsUnchanged`: 임의의 RGBA 배열을 `.brown`으로 바꾸면 입력과 같습니다.
  - `transparentPixelsStayTransparent`: 알파 0 픽셀은 모든 털 색에서 바이트가 그대로입니다.
  - `darkPixelsKeepColor`: `#0F0F0F` 불투명 픽셀은 black 외의 털 색에서 그대로이고, black에서는 `#F2C94C`가 됩니다.
  - `brightnessOrderPreserved`: 원본 팔레트의 13색(시트에서 뽑은 `#41332E`…`#CBAC8F`)을 ginger로 바꿨을 때 밝기 순서가 유지됩니다.
  - `extremesHitRampEnds`: 원본에서 가장 어두운 비눈 색 `#41332E`는 ginger 첫 기준점 `#5A2410`, 가장 밝은 `#CBAC8F`는 마지막 기준점 `#FFD38A`가 됩니다.
- [ ] **Step 2: 테스트 실패 확인** — `swift test --package-path Packages/TaskbarCore --filter CatPaletteTests` → 컴파일 실패
- [ ] **Step 3: 구현** — 참조 스크립트의 보간 방식을 따릅니다. 밝기 최소·최대는 입력 배열의 불투명하고 밝기 40 초과인 픽셀에서 구합니다.
- [ ] **Step 4: 테스트 통과 확인** — 같은 명령 → PASS
- [ ] **Step 5: `CREDITS.md` 작성** — 그림 제목 "16-Bit Kitty", 작가 Maze.Bit.Boutique, 원본 주소 `https://mxmaze.itch.io/16-bit-kitty-free`, 라이선스 CC BY 4.0(`https://creativecommons.org/licenses/by/4.0/`), "털 색을 바꿔 사용함"을 적습니다.
- [ ] **Step 6: 커밋**

### Task 2: 고양이 설정

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarSettings.swift`
- Modify: `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarSettingsTests.swift`
- Modify: `App/UI/SettingsView.swift`

**Interfaces:**
- Produces: `TaskbarSettings.catsEnabled: Bool`, `TaskbarSettings.catCount: Int`(항상 `catCountRange` 안), `public static let catCountRange = 1...5`, `public static let defaultCatCount = 2`. `init`에 `catsEnabled: Bool = false, catCount: Int = 2` 인자가 추가됩니다.

- [ ] **Step 1: 테스트 작성**
  - `catDefaults`: 기본값은 꺼짐, 2마리입니다.
  - `catCountClamped`: `catCount: 0`은 1, `9`는 5가 됩니다. 디코딩한 값도 같은 범위로 고정됩니다.
  - `oldSettingsDecodeCatDefaults`: 고양이 키가 없는 기존 JSON은 기본값으로 읽힙니다.
- [ ] **Step 2: 실패 확인** — `--filter TaskbarSettingsTests`
- [ ] **Step 3: 구현** — 다른 설정과 같은 `decodeIfPresent ?? defaults` 방식입니다.
- [ ] **Step 4: 통과 확인**
- [ ] **Step 5: 설정 화면** — "작업표시줄" 영역 다음에 `Section("고양이")`를 추가합니다. `Toggle("작업표시줄 고양이", isOn:)`와 `Stepper("고양이 \(n)마리", value:, in: catCountRange)`를 두고, 스테퍼는 꺼져 있을 때 비활성입니다.
- [ ] **Step 6: 커밋**

### Task 3: 고양이 시뮬레이션

**Files:**
- Create: `Packages/TaskbarCore/Sources/TaskbarCore/CatSim.swift`
- Create: `Packages/TaskbarCore/Tests/TaskbarCoreTests/CatSimTests.swift`

**Interfaces:**
- Consumes: `CatCoat` (Task 1)
- Produces:
  - `public struct CatWorld: Sendable { barWidth: CGFloat; floorY: CGFloat; iconTops: [String: CGRect]; trash: CGRect?; trashEmpty: Bool; reduceMotion: Bool }`. 좌표는 패널 아래쪽이 y=0인 AppKit 방향입니다. `iconTops`는 버튼 ID별 아이콘 사각형(고양이가 올라설 윗면은 `maxY`)입니다.
  - `public enum CatPose: Sendable, Equatable { case idle, walk, run, sit, sleep, jump }`
  - `public struct Cat: Sendable, Identifiable { id: Int; coat: CatCoat; position: CGPoint; facingRight: Bool; pose: CatPose; inTrash: Bool; ... }`. 나머지 내부 상태(목표, 남은 시간, 속도, 프레임 시간)는 구현자가 정합니다.
  - `public struct CatSim: Sendable { public init(count: Int, world: CatWorld, rng: some RandomNumberGenerator); public private(set) var cats: [Cat]; public mutating func setCount(_ n: Int); public mutating func step(dt: TimeInterval, world: CatWorld); public mutating func noteIconClick(_ id: String); public var frame(for cat: Cat) -> (column: Int, row: Int) }`. RNG는 `CatSim`이 보관하며, 테스트는 시드 고정 RNG를 넣습니다.
  - `public static let zoomiesChance = 0.05`

**동작 값:** 걷기 20pt/s, 달리기 90pt/s, 점프는 0.45초 포물선(최고점은 출발·도착 중 높은 쪽 + 14pt), 중력 낙하 600pt/s². 대기 1~4초, 앉기 3~8초, 잠자기 10~30초, 아이콘 위 머무르기 3~10초, 우다다 모인 뒤 3초. 휴지통 안 고양이는 `trash.midX`, `trash.minY + 4`에 `sleep` 포즈로 있습니다. 우다다 때 고양이들은 클릭한 아이콘 `midX` ±24pt 안에 모입니다.

**프레임 매핑:** idle → (0,0) 고정. walk → 행 0 열 0~2 반복, 8fps. run → walk와 같은 프레임, 16fps. sit → 행 1 열 0~2를 한 번 재생 후 열 2 유지. sleep → 행 2 열 0~2 반복, 4fps. jump → 오를 때 (0,1), 내려올 때 (1,0).

- [ ] **Step 1: 테스트 작성** (시드 고정 RNG, 막대 폭 800, 아이콘 3개, 휴지통 있음)
  - `spawnsCountCatsWithDistinctCoats`: `count: 5`면 고양이 5마리, 털 색은 `CatCoat.allCases`의 앞 5개 순서입니다. `setCount(2)`는 뒤에서부터 지웁니다.
  - `catsStayInsideBar`: 60초 동안 30Hz로 진행해도 모든 고양이의 x는 `0...barWidth-16` 안입니다. 도중에 `barWidth`를 400으로 줄여도 1초 안에 다시 범위 안입니다.
  - `jumpLandsOnIconTop`: 충분히 오래 진행하면 적어도 한 번은 고양이 y가 어떤 아이콘의 `maxY`와 같고 x가 그 아이콘 가로 범위 안입니다.
  - `catOnRemovedIconFalls`: 아이콘 위의 고양이가 있는 상태에서 그 아이콘을 `iconTops`에서 빼면 1초 안에 y가 `floorY`가 됩니다.
  - `trashOnlyWhenEmpty`: `trashEmpty: false`인 동안은 아무도 `inTrash`가 아닙니다. `true`로 두고 충분히 진행하면 한 마리가 `inTrash`입니다. 다시 `false`로 바꾸면 1초 안에 `inTrash`인 고양이가 없습니다.
  - `atMostOneCatInTrash`: 어느 순간에도 `inTrash` 고양이는 0~1마리입니다. 휴지통 고양이를 `setCount`로 지운 뒤 충분히 진행하면 다른 고양이가 들어갈 수 있습니다.
  - `zoomiesChanceRespected`: 같은 시드로 `noteIconClick`을 2000번 부르면 우다다 발생 횟수가 60~140 사이입니다(기대값 100).
  - `zoomiesGatherAtIcon`: 우다다가 일어나도록 시드를 고른 상태에서 진행하면 모든 고양이가 `run` 포즈를 거쳐 클릭한 아이콘 `midX` ±24pt 안에 모입니다.
  - `zoomiesRetarget`: 우다다 중 다른 아이콘을 클릭해 다시 우다다가 일어나면 고양이 수는 그대로이고 목표만 새 아이콘으로 바뀝니다.
  - `reduceMotionKeepsCatsStill`: `reduceMotion: true`면 30초 동안 어떤 고양이의 x도 바뀌지 않고, 포즈는 `idle`·`sit`·`sleep`뿐이며, `noteIconClick`은 아무 일도 일으키지 않습니다.
  - `frameMapping`: 포즈별 `frame(for:)`가 위 프레임 매핑 표와 같습니다.
- [ ] **Step 2: 실패 확인** — `--filter CatSimTests`
- [ ] **Step 3: 구현** — 고양이마다 작은 상태 기계(대기→걷기/앉기/잠/아이콘 점프/휴지통 가기)를 둡니다. 다음 행동은 RNG로 고릅니다. `facingRight`는 이동 방향을 따릅니다.
- [ ] **Step 4: 통과 확인** — 전체 테스트도 실행해 기존 테스트가 깨지지 않았는지 봅니다.
- [ ] **Step 5: 커밋**

### Task 4: 고양이 패널과 그리기

**Files:**
- Create: `App/UI/CatOverlayController.swift` (패널 생성·위치·켜고 끄기, 시뮬레이션 보관)
- Create: `App/UI/CatOverlayView.swift` (`TimelineView` + `Canvas` 그리기)
- Modify: `App/UI/TaskbarPanelController.swift` (주 화면의 `ScreenModel`을 고양이 컨트롤러에 넘김)
- Modify: `App/Store/TaskbarStore.swift` (`var onItemClick: ((String) -> Void)?`, `click(_:)`에서 호출)
- Modify: `App/TaskbarApp.swift` (컨트롤러 시작)

**Interfaces:**
- Consumes: `CatSim`, `CatWorld`, `CatPalette.recolor`, `TaskbarSettings.catsEnabled/catCount`, `ScreenModel.layout`(`buttonFrames`, `trashFrame`, `barHeight`), `TrashService.status`, `Theme.reduceMotion`
- Produces: `@MainActor final class CatOverlayController { init(store: TaskbarStore); func attach(model: ScreenModel, screen: NSScreen) }`

- [ ] **Step 1: 시트 읽기와 털 색 이미지** — 번들에서 `kitty-brown-sheet.png`를 RGBA8로 읽어 `CatCoat`마다 `CatPalette.recolor`를 한 번씩 적용하고 `CGImage`로 캐시합니다. 각 프레임은 16×16으로 잘라 둡니다.
- [ ] **Step 2: 패널** — 주 화면 아래쪽에 폭은 화면 폭, 높이는 `barHeight + 32`인 `NSPanel`을 띄웁니다. 작업표시줄 패널과 같은 스타일·`collectionBehavior`, `ignoresMouseEvents = true`, 레벨은 작업표시줄 패널 바로 위입니다. 콘텐츠는 `accessibilityHidden(true)`입니다. 설정이 꺼지면 패널을 닫고 시뮬레이션을 버립니다. 켜지면 다시 만듭니다. 화면 구성이 바뀌면 위치를 다시 맞춥니다.
- [ ] **Step 3: 세계 만들기** — `ScreenModel.layout`의 버튼 프레임(막대 좌표, y 아래 방향)을 패널 좌표로 바꿔 `iconTops`에 넣습니다. 아이콘 사각형은 버튼 중앙의 `DesignTokens.iconSize` 정사각형입니다. 잘린 버튼(`isButtonClipped`)은 뺍니다. `floorY`는 2pt, `trash`는 `trashFrame` 안의 아이콘 사각형, `trashEmpty`는 `status == .empty`입니다.
- [ ] **Step 4: 그리기** — `TimelineView(.animation(minimumInterval: 1/30))` 안에서 `dt`로 `step`하고, `Canvas`에 고양이마다 프레임을 16pt로 그립니다. `interpolation(.none)`, `facingRight`면 좌우 반전합니다. 휴지통 안 고양이는 휴지통 아이콘 윗부분 위쪽만 보이도록 잘라 그립니다.
- [ ] **Step 5: 클릭 연결** — `TaskbarStore.click(_:)`에서 `onItemClick?(item.id)`를 부르고, 컨트롤러가 `sim.noteIconClick`에 넘깁니다.
- [ ] **Step 6: 빌드와 실행** — 빌드 명령 → `** BUILD SUCCEEDED **`. 설정 파일에서 `catsEnabled`를 켤 수 없으면 구현 세션이 사용자에게 설정 창에서 켜 달라고 요청합니다.
- [ ] **Step 7: 확인**
  - `screencapture -x -R0,<화면높이-80>,<화면폭>,80`으로 몇 초 간격 3장을 찍어 고양이가 보이고 자리가 바뀌는지 봅니다.
  - `ps -o %cpu= -p $(pgrep -x Taskbar)`를 10초 동안 몇 번 재서 고양이 켠 상태 평균이 3% 미만인지 봅니다. 끈 상태는 켜기 전과 같아야 합니다.
  - 휴지통이 비어 있으면 1분 안에 고양이 한 마리가 휴지통에 들어가는지 캡처로 봅니다.
- [ ] **Step 8: 커밋**

### Task 5: 고양이 화면 고르기와 CPU 줄이기

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/TaskbarSettings.swift`, `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarSettingsTests.swift`
- Modify: `App/UI/SettingsView.swift`
- Modify: `App/UI/CatOverlayController.swift`, `App/UI/CatOverlayView.swift`
- Modify: `App/UI/TaskbarPanelController.swift`, `App/TaskbarApp.swift` (필요한 만큼)

**Interfaces:**
- Produces: `TaskbarSettings.catDisplays: [String]` (디스플레이 UUID 문자열, `CGDisplayCreateUUIDFromDisplayID`로 얻음). 기본값 `[]`. 비어 있으면 주 화면을 뜻합니다. `init`에 `catDisplays: [String] = []`가 추가됩니다. 중복은 제거합니다.
- `TaskbarPanelController`는 주 화면 하나 대신 화면별 `(ScreenModel, NSScreen)` 목록을 고양이 컨트롤러에 넘깁니다.

- [ ] **Step 1: 설정 테스트** — `catDisplaysDefaultEmpty`(기본 `[]`), `catDisplaysDedup`(중복 제거, 순서 유지), `oldSettingsDecodeCatDisplays`(키 없는 JSON은 `[]`).
- [ ] **Step 2: 설정 구현** — 다른 설정과 같은 `decodeIfPresent ?? defaults` 방식입니다.
- [ ] **Step 3: 대상 화면 고르기** — 연결된 화면 중 UUID가 `catDisplays`에 있는 화면을 고릅니다. 하나도 없으면 주 화면(`NSScreen.screens.first`)입니다.
- [ ] **Step 4: 화면별 고양이** — 대상 화면마다 패널과 `CatSim`을 하나씩 둡니다. 화면이 빠지거나 선택에서 빠지면 그 화면의 패널과 시뮬레이션을 버립니다. 아이콘 클릭은 그 아이콘이 있는 화면의 시뮬레이션에 넘깁니다(아이콘 ID가 있는 시뮬레이션 모두에 넘겨도 됩니다).
- [ ] **Step 5: 설정 화면** — "고양이" 영역에 "고양이가 나올 화면" 목록을 둡니다. 연결된 화면마다 `Toggle(screen.localizedName)`이고, 실제로 고양이가 나오는 화면이 켜진 상태로 보입니다. 켜진 화면이 하나뿐이면 그 토글은 비활성입니다. 고양이가 꺼져 있으면 목록 전체가 비활성입니다. 화면이 연결·해제되면 목록이 갱신됩니다.
- [ ] **Step 6: CPU 줄이기** — 고양이 켠 상태 평균 CPU가 화면 하나당 3% 미만이 되게 합니다. `TimelineView`+`Canvas` 대신 30Hz 타이머(또는 `CADisplayLink`)와 고양이마다 `CALayer`(`contents`=프레임 `CGImage`, `magnificationFilter = .nearest`, 반전은 `transform`)로 그려도 됩니다. 모습이 바뀌지 않은 고양이 레이어는 건드리지 않고, `CATransaction.setDisableActions(true)`로 암시적 애니메이션을 끕니다. 동작 줄이기가 켜져 있으면 갱신을 초당 4번 이하로 줄입니다. 휴지통 안 고양이는 아이콘 세로 가운데보다 위쪽만 보이게 자릅니다.
- [ ] **Step 7: 빌드·확인·커밋**

### Task 6: 앉기·잠자기 프레임 다듬기

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/CatSim.swift`
- Modify: `Packages/TaskbarCore/Tests/TaskbarCoreTests/CatSimTests.swift`

**배경:** 시트 2행은 선 모습(열 0) → 몸을 낮추는 모습(열 1) → 앉은 모습(열 2)이고, 3행은 앉아서 조는 모습(열 0) → 엎드려 자는 두 장(열 1, 2)입니다. 앉기가 끝날 때 일어서는 동작이 없고, 잠자기가 열 0~2를 반복해 앉았다 엎드렸다를 되풀이해서 어색합니다.

**프레임 매핑(바뀌는 부분):**
- sit → 시작부터 행 1 열 0→1→2를 6fps로 한 번 재생한 뒤 열 2 유지. 앉기 남은 시간이 0.5초 이하가 되면 열 2→1→0으로 거꾸로 재생해 일어납니다. 앉기 전체 시간이 1초보다 짧아도 프레임이 튀지 않게 합니다(내려가기와 일어나기 중 남은 시간 기준을 우선).
- sleep → 처음 0.5초는 행 2 열 0, 그다음은 열 1과 2를 2fps로 반복합니다. 잠에서 깰 때(남은 시간 0.5초 이하) 다시 열 0을 보여 줍니다. 휴지통 안 고양이처럼 끝없이 자는 경우에는 깨는 프레임이 없습니다.

- [ ] **Step 1: 테스트 수정** — `frameMapping`을 위 표에 맞게 고칩니다. 앉기 시작·유지·일어나기, 잠자기 시작·반복·깨기의 프레임을 각각 확인합니다.
- [ ] **Step 2: 실패 확인 → 구현 → 통과 확인** — 전체 테스트도 실행합니다.
- [ ] **Step 3: 커밋**

### Task 7: 휴지통에서 스스로 나오기

**Files:**
- Modify: `Packages/TaskbarCore/Sources/TaskbarCore/CatSim.swift`
- Modify: `Packages/TaskbarCore/Tests/TaskbarCoreTests/CatSimTests.swift`

**동작 값:** 휴지통 머무르기 20~60초(`trashStayTime`). 시간이 다 되면 휴지통 입구에서 바닥으로 점프해 나와 평소처럼 다음 행동을 고릅니다. 휴지통이 차면 지금처럼 바로 나옵니다. 고양이가 휴지통에서 나오면(스스로든 휴지통이 차서든, 또는 휴지통 고양이가 `setCount`로 지워져도) 60~180초(`trashCooldown`) 동안 모든 고양이가 휴지통을 고르지 않습니다. 동작 줄이기가 켜져 있으면 점프 대신 휴지통 옆 바닥으로 바로 옮깁니다.

- [ ] **Step 1: 테스트** — `trashCatLeavesAfterStay`(휴지통이 계속 비어 있어도 들어간 고양이는 60초+점프 시간 안에 `inTrash`가 아님), `trashCooldownBlocksReentry`(나온 뒤 60초 동안은 아무도 `inTrash`가 아님). 기존 `trashOnlyWhenEmpty`, `atMostOneCatInTrash`는 새 동작에 맞게 진행 시간만 조정합니다.
- [ ] **Step 2: 실패 확인 → 구현 → 통과 확인** — 전체 테스트도 실행합니다.
- [ ] **Step 3: 커밋**

## 완료 기준

- `swift test --package-path Packages/TaskbarCore` 전체 통과
- Release 빌드 성공, 앱 실행 중
- 설정에서 고양이를 켜면 고른 화면(기본 주 화면)의 작업표시줄에 지정한 마릿수만큼 서로 다른 색 고양이가 보이고, 끄면 사라집니다.
- 고양이 위를 클릭해도 작업표시줄 버튼이 눌립니다.
- 동작 줄이기가 켜져 있으면 고양이가 움직이지 않습니다.
- 고양이를 켠 상태의 앱 CPU 사용률이 화면 하나당 평균 3% 미만입니다.
