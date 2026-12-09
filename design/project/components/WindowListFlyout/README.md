# WindowListFlyout

화면 기록 권한이 없을 때 ThumbnailFlyout 대신 띄우는 창 제목 목록입니다.

- 여는 때와 위치는 ThumbnailFlyout과 같습니다.
- 머리글: 앱 이름, `caption-strong`.
- 행: 높이 `menu-item-height`, 글자 `body`. 맨 앞 창은 체크 글리프, 최소화된 창은 오른쪽에 "최소화됨"(`text-secondary`).
- 아래쪽 안내: "창 미리보기를 보려면 화면 기록 권한을 허용하세요." + "권한 설정 열기" 링크 버튼(`accent`). 시스템 설정의 화면 기록 항목을 엽니다. 설정에서 "안내 숨기기"를 켜면 이 줄을 그리지 않습니다.
- 키보드: 위·아래 화살표로 행 이동, Enter로 창 선택, Esc로 닫기.
