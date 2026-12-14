# TaskbarButton

앱 하나를 나타내는 버튼으로, 아이콘과 맨 앞 창 제목, 실행 상태 막대를 보여 줍니다.

- 크기: 높이 `button-height`, 너비 `button-min-width`~`button-max-width`, 좌우 여백 `button-padding-x`, 모서리 `radius-sm`.
- 내용: 아이콘 `icon-size`, 레이블 `caption`(`text-primary`, 한 줄 말줄임), 아이콘과 레이블 사이 `space-8`.
- 표시 막대: 버튼 아래 끝에서 `space-2` 위, 가운데 정렬. 실행 중은 `indicator-width-rest` × `indicator-height`, `indicator-rest`. 맨 앞은 `indicator-width-active`, `accent`. 167ms로 길이와 색을 바꿉니다.
- 카드: 채움이 있는 상태(맨 앞, 포인터 올림, 미리보기나 우클릭 메뉴 열림, 누름)에서는 늘 1pt 테두리를 두릅니다. 테두리는 채움 바깥, 막대 배경 위에 있어 배경보다 조금 어둡습니다. 아래쪽은 `button-stroke-bottom`, 나머지는 `button-stroke`입니다. 채움은 테두리를 뺀 안쪽이라 기본 크기에서 높이 38pt입니다.
- 겹친 카드: 창이 둘 이상이고 버튼에 채움이 있을 때만 채움을 카드 두 장으로 그립니다. 창이 셋 이상이어도 두 장입니다.
  - 앞 카드는 오른쪽에서 `button-stack-peek` + `button-stack-gap`만큼 줄고, 그 자리에 막대 배경이 `button-stack-gap`, 뒤 카드의 오른쪽 가장자리(테두리 포함)가 `button-stack-peek`만큼 보입니다.
  - 두 카드는 높이, 채움, 테두리가 같습니다. 대비 증가에서는 테두리가 `text-secondary`가 되어 두 장이 뚜렷하게 나뉩니다.
  - 버튼 크기, 클릭 영역, 아이콘과 표시 막대 자리는 바뀌지 않습니다.
- 상태 표는 README의 "상태 표현"을 따릅니다.
- 접근성 레이블: "앱 이름, 창 제목" 순서로 읽고, 맨 앞이면 "맨 앞", 배지가 있으면 "알림 N개"를 덧붙입니다. 실행 중이 아니면 "실행 안 함"을 덧붙입니다.
- 접근성 값: 창이 둘 이상이면 "창 N개", 종료를 기다리는 중이면 "종료 중"을 읽습니다.
- 사용하는 쪽이 줄 것: 앱 아이콘, 앱 이름, 맨 앞 창 제목, 실행·맨 앞 여부, 창 수, 배지 값.
