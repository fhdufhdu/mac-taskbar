# WindowListFlyout

화면 기록 권한이 없을 때 ThumbnailFlyout 대신 띄우는 창 제목 목록입니다.

- 여는 때와 위치는 ThumbnailFlyout과 같습니다.
- 머리글: 앱 이름, `caption-strong`.
- 행: 높이 `menu-item-height`, 글자 `body`. 맨 앞 창은 체크 글리프, 최소화된 창은 오른쪽에 "최소화됨"(`text-secondary`).
- 권한 안내 문구와 버튼은 없습니다. 창 제목 목록만 보여 줍니다. 화면 기록 권한은 설정 창의 "권한" 섹션에서 확인하고 엽니다.
- 키보드: 키 창이 되지 않으므로 키보드 조작이 없습니다. 각 행에는 VoiceOver 동작 "닫기"가 있습니다. 포인터가 버튼과 창 목록을 벗어나면 닫힙니다.
