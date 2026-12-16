# 전체 점검 체크리스트

Taskbar 최종 빌드(BASE 96767b2)를 `docs/intent.md`의 완료 기준과 구현 계획의 Review Focus에 비추어 점검한 결과입니다. 점검은 입력 장치(마우스·키보드)와 시스템 설정을 건드리지 않고 했습니다. 그래서 실제 클릭·키 입력·모니터 연결처럼 사람 손이 필요한 항목은 "확인하지 못함"으로 두고 아래 "사용자 확인 필요"에 모았습니다.

- `swift test`(TaskbarCore): 164개 테스트, 12개 스위트 통과
- Release 서명 빌드(`le run apple-signing -- scripts/build-signed.sh Release`): 성공, 로그 `.superpowers/sdd/2026-12-09-taskbar/evidence/task-17/release-build.log`
- 점검 시점에 Mac 화면이 잠겨 있어 이번 점검에서는 스크린샷을 새로 찍지 못했습니다. 화면 증거는 이전 Task가 모은 파일을 인용합니다.

증거 파일은 로컬에만 있고 git에 올라가지 않습니다(`.superpowers/`는 git 무시 대상).

## 완료 기준

| 기준 | 확인 방법 | 결과 | 근거 파일 |
| --- | --- | --- | --- |
| 1a. 독 숨기기 켜면 자동 가리기, 지연 1000초, 16pt 적용 | 실행 중 독 설정을 `defaults read`로 읽음(autohide=1, delay=1000, tilesize=16, orientation=bottom). Mission Control 화면 캡처로 독이 보이지 않는 것을 확인 | ✅ | 화면과 `defaults read` 출력으로 확인(2026-12-14), 파일 없음 |
| 1b. 끄거나 종료하면 원래 값으로 복원 | 정상 종료(SIGTERM) 뒤 tilesize가 원래 값 64로 돌아오고, 재실행 뒤 다시 16 | ✅ | 화면과 `defaults read` 출력으로 확인(2026-12-14), 파일 없음 |
| 1c. 설정 화면 "독 복원" 버튼 | 버튼을 누르는 입력을 하지 않음. 판단 로직은 단위 테스트(`DockAutohideTests`)만 확인 | 확인하지 못함 — 입력 장치를 쓰지 않음 | `Packages/TaskbarCore/Tests/TaskbarCoreTests` |
| 2a. 모니터마다 아래쪽에 작업표시줄 하나 | `CGWindowListCopyWindowInfo`로 Taskbar 패널을 읽음: 화면 3개에 48pt 패널 3개, 로그 "panels synced: created 3" | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-17/launch-log.txt`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-6/01-default-d1.png` |
| 2b. 정렬·단추 합치기·자기 화면만·작은 단추 옵션 | 설정 값을 바꿔 재실행한 스크린샷과 `TaskbarLayoutTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-6/02-center-*.png` ~ `06-center-nolabels-*.png`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/center-bar.png` |
| 2c. 모니터 연결·분리 | 모니터를 직접 뽑고 꽂을 수 없음. 코드 경로(`syncPanels`)만 읽음 | 확인하지 못함 — 하드웨어 조작 필요 | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-6/` 보고서 |
| 3a. 앱 버튼(아이콘, 맨 앞 창 제목, 실행·활성 막대, 최소화 창 포함) | 스크린샷과 `TaskbarItemsTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-6/01-default-d1.png`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/leading-bar.png` |
| 3b. 알림 배지 | 독이 숨겨진 상태에서도 시스템 설정 배지 "1"이 읽히고 버튼 위에 그려짐 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-13/dock-hidden.txt`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-13/empty-dialog.png` |
| 3c. 호버·눌림 모양 | 포인터를 올리지 않아 보지 못함 | 확인하지 못함 — 입력 장치를 쓰지 않음 | `task-6-report.md` |
| 4a. 핀: 처음 실행 때 독에서 가져오기, 순서 바꾸기, 고정·고정 해제 | 임시 훅으로 드롭 함수를 호출해 순서 변경·저장·재실행 유지 확인, `PinListTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-14/pins-*.txt`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16/06a-before-move.png` ~ `08-after-repin-restore.png` |
| 4b. 실제 드래그 | 마우스 드래그를 하지 않음 | 확인하지 못함 — 입력 장치를 쓰지 않음 | `task-14-report.md` |
| 5a. 휴지통 위치(마지막 앱 뒤 구분선 다음), 열기, 파일 이동, 상태 아이콘 | 스크린샷과 훅 호출(열기·moveToTrash) 결과 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/center-bar.png`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-13/trash-open.png` |
| 5b. 휴지통 비우기(우클릭 메뉴, 확인 창) | 확인 창 외형은 확인(`empty-dialog.png`). 실제 비우기와 Esc 취소는 시험하지 않음 | 확인하지 못함 — 되돌릴 수 없는 동작이고 키 입력을 쓰지 않음 | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-13/empty-dialog.png` |
| 5c. 파일 끌어다 놓기 | 실제 드래그를 하지 않음(함수 호출로만 확인) | 확인하지 못함 — 입력 장치를 쓰지 않음 | `task-13-report.md` |
| 6a. 클릭 규칙(창 있음: 앞으로·최소화·복원, 숨긴 앱 풀기, 실행 안 한 핀 실행) | 훅으로 클릭 핸들러를 호출해 순환 확인, `ClickActionTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-7/click2.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-7/hidden.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hook-run2.log` |
| 6b. 창 없는 실행 중 앱 클릭 = reopen | TextEdit 창을 모두 닫은 뒤 클릭 호출 → 새 창. Finder 창 0개는 사용자 창이라 시험하지 않음 | ✅ (TextEdit). Finder는 아래 사용자 확인 | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hook-run2.log` |
| 6c. 우클릭 메뉴 항목·순서, "새 창" 조건부 표시, 옵션 하위 메뉴 | 훅으로 메뉴를 띄워 항목 로그와 스크린샷 확인, `NewWindowMenuItemTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hook-run2.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/submenu-d1.png`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/finder-new-window-d1.png` |
| 6d. 실제 우클릭·Control+클릭 | 마우스 입력을 하지 않음 | 확인하지 못함 — 입력 장치를 쓰지 않음 | `task-12-report.md` |
| 6e. 호버 Q·W 판단·창 닫기·종료 | 훅으로 호버 핸들러와 dispatch를 호출, 글자 변환 로그, `HoverKeysTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hover-key-tap.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hook-run2.log` |
| 6f. 실제 Q·W 키 입력(이벤트 탭이 키를 삼키고 호버를 벗어나면 풀림) | 키 입력을 하지 않음 | 확인하지 못함 — 입력 장치를 쓰지 않음 | `task-16B-report.md` |
| 7a. 최대화·아래쪽 타일 창이 막대와 겹치면 줄임, 전체 화면은 건드리지 않음 | System Events로 TextEdit 창 프레임을 바꿔 결과 읽음 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-8/fill.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-8/fullscreen.log` |
| 7b. 실행 중 막대 높이 48→36 전환과 해상도 변경 때 다시 계산 | 단위 테스트(`reconcileGrowsBackWhenThinner`)만. 실제 해상도 변경은 하지 않음 | 확인하지 못함 — 시스템 설정 변경 금지 | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-8/` 보고서 |
| 8a. 창 썸네일 미리보기(화면 기록 허용) | 훅으로 호버 핸들러 호출, 썸네일 스크린샷 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/center-single-preview.png` |
| 8b. 권한 없을 때 창 제목 목록만(안내 문구 없음) | 목록 분기를 강제해 스크린샷 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/list-no-hint.png` |
| 8c. 표시 지연·닫힘 지연 설정(기본 500·300ms, 0~2000) | 설정 값을 바꿔 실행한 로그와 `TaskbarSettingsTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16A/run2.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16C/closedelay-log.txt` |
| 8d. 모양 시스템·라이트·다크 | 앱·패널·설정 창·플라이아웃·확인 창의 effectiveAppearance가 즉시 바뀌는 로그는 확인. 눈으로 본 스크린샷은 화면 잠김으로 없음 | 확인하지 못함 — 화면 잠금(R19) | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16C/appearance-log.txt` |

## Review Focus

| 항목 | 확인 방법 | 결과 | 근거 파일 |
| --- | --- | --- | --- |
| 1. 정상 종료 때 독 복원, 다음 실행 때 다시 숨김 | 이번 점검에서 SIGTERM 종료 → tilesize 64 복원 → Release 재실행 → 16 | ✅ | 화면과 `defaults read` 출력으로 확인(2026-12-14), 파일 없음 |
| 2. 원래 값이 "키 없음"인지 `true`인지에 따라 복원 | 원래 값 `false/0`은 이번에 확인. 키 없음·`true/0.2` 경우는 Task 9가 확인(키 삭제·값 복원), `DockAutohideTests` | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-9/cycles.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-17/dock-cycle.txt` |
| 3. 모니터 연결·분리·해상도 변경 | 현재 3개 패널 생성은 확인. 분리한 화면의 패널 제거와 창 회피 영역 재계산은 실제로 시험하지 못함 | 확인하지 못함 — 하드웨어 조작 필요 | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-17/launch-log.txt` |
| 4. 빈 제목·긴 제목, 숨긴 앱(⌘H) | 빈 제목은 앱 이름 대체, 숨긴 앱 클릭 시 숨김 풀림을 훅으로 확인. Finder 제목 없는 창 제외 | ✅ | `.superpowers/sdd/2026-12-09-taskbar/evidence/task-7/hidden.log`, `.superpowers/sdd/2026-12-09-taskbar/evidence/task-16B/hook-run1.log`, `WindowFilterTests` |
| 5. "가득 찼을 때" 경계에서 깜빡임 없음 | 20<44 유지, 50≥44 복귀를 `TaskbarLayoutTests`로 확인(실제 버튼을 열고 닫는 시험은 안 함) | ✅ | `Packages/TaskbarCore/Tests/TaskbarCoreTests/TaskbarLayoutTests.swift` |

### 발견한 사항

- ✅ (경미, 주석) `App/Store/TaskbarStore.swift`의 `movePinned` 주석이 "(Option+화살표)"라고 썼으나 최종 수정에서 VoiceOver 동작을 쓴다고 고쳤습니다.
- 점검 중 `window-filter` 로그(일반 subrole 규칙으로 창이 빠진 기록)는 최근 30분 동안 비어 있었습니다. 현재 열린 창 중 규칙에 걸린 것이 없다는 뜻입니다.

## 사용자 결정으로 제외

- **우클릭 메뉴의 "왼쪽으로 이동/오른쪽으로 이동" 제거(R15)**: 고정 앱 순서 바꾸기에 드래그 말고 단일 포인터로 하는 방법이 없어 WCAG 2.5.7(드래그 동작의 대안)을 충족하지 않습니다. VoiceOver의 "왼쪽으로 이동"·"오른쪽으로 이동" 동작은 남아 있습니다. Option+←/→ 키 입력은 R18로 키보드 모드 코드를 지울 때 함께 사라졌습니다.
- **⌃⌥T 제거(R17·R18)**: 키보드만으로 작업표시줄에 들어갈 방법이 없어 WCAG 2.1.1(키보드)을 충족하지 않습니다. 키보드 조작은 열려 있는 우클릭 메뉴 안으로 한정되고 메뉴를 키보드로 여는 방법은 없으며, 작업표시줄 버튼 조작은 VoiceOver 동작(기본 동작, 메뉴 보기, 순서 이동)으로만 합니다.

## 사용자 확인 필요

| 항목 | 이렇게 확인합니다 |
| --- | --- |
| 실제 우클릭·Control+클릭 | 실행 중인 앱 버튼을 우클릭하고 Control+클릭해서 두 방법 모두 같은 메뉴가 버튼 위에 가운데 정렬로 뜨는지 봅니다. |
| 휴지통 비우기 확인 창 Esc | 휴지통에 임시 파일을 넣고 우클릭 > "휴지통 비우기"에서 Esc를 눌러 아무것도 지워지지 않고 창이 닫히는지 봅니다. |
| 시스템 동작 줄이기·투명도 줄이기·대비 증가 | 시스템 설정 > 손쉬운 사용 > 디스플레이에서 각각 켜고 작업표시줄·미리보기가 단색, 굵은 테두리, 움직임 없음으로 바뀌는지 봅니다. |
| 드래그 화면 | 고정 앱 버튼을 끌어 순서를 바꾸고, 고정하지 않은 앱을 고정 영역에 놓고, 파일을 휴지통에 끌어다 놓아 봅니다. 놓는 자리 표시와 결과를 봅니다. |
| VoiceOver 낭독 | VoiceOver를 켜고 버튼에서 레이블(앱 이름, 창 제목, 맨 앞, 알림 개수), 창이 둘 이상일 때의 값("창 N개")과 "메뉴 보기"·"왼쪽으로 이동" 동작을 들어 봅니다. |
| Option 키 교체 | 우클릭 메뉴에서 Option을 누른 채 "종료"가 "강제 종료"로 바뀌는지 봅니다. |
| Finder "새 창"·창 0개 reopen | Finder 창을 모두 닫고 Finder 버튼을 눌러 새 창이 뜨는지, 우클릭 메뉴의 "새 창"으로 창이 열리는지 봅니다. |
| 실제 Q·W 키 입력 | 앱 버튼에 포인터를 올리고 Q로 종료, 미리보기 카드에서 W로 창 닫기를 해 보고, 포인터를 벗어난 뒤 q·w가 일반 입력으로 돌아오는지 다른 앱에서 칩니다. |
| 일반 subrole 필터로 사라지는 창 | 평소처럼 쓰다가 `log show --last 1h --predicate 'subsystem == "app.taskbar.Taskbar"'` 로 `window-filter` 줄을 찾고, 창이 보이지 않는 앱이 그 줄에 있는지 봅니다. |
| 하위 메뉴 화면 끝 뒤집힘 | 화면 오른쪽 끝 앱 버튼의 우클릭 메뉴에서 "옵션"을 열어 하위 메뉴가 왼쪽에 뜨는지 봅니다. |
| 모양 라이트·다크·시스템 | 설정 > 모양을 세 값으로 바꾸며 작업표시줄·미리보기·우클릭 메뉴·설정 창·확인 창 색을 보고, 대비 증가를 켠 상태도 봅니다. |
| 모니터 연결·분리 | 모니터를 뽑으면 그 화면 패널이 사라지고 남은 화면 창 회피가 맞는지, 다시 꽂으면 패널이 생기는지 봅니다. 해상도도 바꿔 봅니다. |
| 독 복원 버튼 | 설정 > "독 복원"을 눌러 독이 다시 나타나고 "독 숨기기" 토글이 꺼지는지 봅니다. |
| 호버·눌림 모양 | 버튼 위에 포인터를 올리고 누른 상태의 채움 색이 디자인과 맞는지 봅니다. |
| 창이 둘 이상인 버튼의 겹친 카드 | 창이 2개 이상인 앱 버튼에 포인터를 올리고, 미리보기로 포인터를 옮기고, 버튼을 눌러 봅니다. 그동안 카드 두 장이 겹쳐 보이고, 벗어나면 배경과 겹침이 함께 사라지는지, 아이콘과 표시 막대가 움직이지 않는지 봅니다. 창이 1개인 앱은 카드가 한 장인지 봅니다. |
| 백그라운드에서 창 캡처 | 설정 > "백그라운드에서 창 캡처"를 끄고 미리보기를 띄우지 않은 채 몇 초 기다려, 메뉴 막대의 보라색 화면 녹화 표시기가 사라지는지 봅니다. 미리보기를 띄운 적 없는 창을 최소화하면 썸네일 자리에 앱 아이콘이 보이는지 봅니다. 다시 켜고 창을 2초 넘게 앞에 둔 뒤 최소화하면 그 창의 마지막 화면이 보이는지 봅니다. |
| 창별 단추와 합치기 | 설정 > "작업표시줄 단추 합치기"를 "안 함"으로 두고 창이 둘 이상인 앱에서 창마다 단추가 나란히 생기는지, 막대가 아이콘 아래에 단추마다 하나씩 있는지 봅니다. 단추를 눌러 그 창만 앞으로·최소화·복원되는지, 포인터를 올리면 그 앱의 모든 창 미리보기가 열리는지, 단추 하나를 끌면 같은 앱 단추가 함께 움직이는지 봅니다. 앱을 많이 열어 꽉 차면 모든 단추가 같은 너비로 줄고 제목이 "…" 없이 잘리는지 봅니다. "작업표시줄이 꽉 찼을 때"로 바꿔 꽉 차면 앱마다 합쳐지되 제목이 남고, 그래도 모자라면 제목이 사라져 아이콘만 보이는지, 창을 닫아 여유가 생기면 제목이 돌아오고 다시 창마다 나뉘는지, "항상"이면 아이콘만 보이는지 봅니다. |
| 설정 지연 입력 | 설정에서 미리보기 지연에 2500을 입력하고 Return을 눌러 2000으로 맞춰지는지 봅니다. |
