# Tooltip

미리보기 플라이아웃을 띄우지 않는 버튼(창이 없는 앱, 실행 중이 아닌 고정 앱, 휴지통) 위에 띄우는 이름표입니다.

- 여는 때: 포인터를 500ms 올리거나 키보드 포커스를 받을 때. 포인터가 떠나거나 Esc를 누르면 닫습니다.
- 모양: `flyout-bg-solid`, `flyout-stroke` 1pt, `radius-sm`, `shadow-tooltip`, 안쪽 여백 6pt × `space-8`, 글자 `caption`.
- 위치: 버튼 위 `space-8`, 가운데 정렬.
- 내용: 앱 이름. 휴지통은 "휴지통 — 항목 N개" 또는 "휴지통 — 비어 있음".
