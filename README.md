<p align="center">
  <img src="icon.png" width="128" alt="술꽂이 앱 아이콘">
</p>

<h1 align="center">술꽂이</h1>

<p align="center">마신 와인과 위스키를 도트 카드로 꽂아두는 iOS 앱</p>

<p align="center">
  <img src="docs/rack.png" width="24%" alt="꽂이 화면">
  <img src="docs/shelf.png" width="24%" alt="선반 화면">
  <img src="docs/detail.png" width="24%" alt="상세 화면">
  <img src="docs/search.png" width="24%" alt="술 검색 화면">
</p>

## 주요 기능

- **라벨 인식**: 라벨 촬영 시 이름, 종류, 빈티지, 숙성 연수, 도수, 지역 자동 입력
- **술 검색**: 와인과 위스키 300여 종을 한글 또는 영어 이름으로 검색, 목록에 없는 술은 직접 입력
- **꽂이**: 카드를 넘겨 보고, 누르거나 위로 당겨 상세 보기
- **선반**: 전체 목록 보기, 이름·지역·향·메모 검색, 최근·별점·가격순 정렬
- **재시음 기록**: 같은 술을 마실 때마다 날짜, 별점, 가격 누적
- **마시고 싶은 술**: 흐린 카드로 보관, 처음 마시면 아래에서부터 색이 차오르는 효과

<p align="center">
  <img src="docs/fill.gif" width="32%" alt="흐린 카드에 색이 차오르는 효과">
  &nbsp;&nbsp;
  <img src="docs/prism.gif" width="32%" alt="무지개 테두리 카드의 홀로그램 효과">
</p>

## 카드 등급

| 마신 횟수 | 테두리 | 효과 |
| --- | --- | --- |
| 2~4번 | 구리 모서리 | 빛줄기 |
| 5~9번 | 은 모서리 | 빛줄기, 반짝이 |
| 10번 이상 | 무지개 | 빛줄기, 반짝이, 홀로그램 |

- 별점 5점: 금색 테두리 (10번 이상은 무지개 우선)
- '동작 줄이기' 설정 시 움직이는 효과 제외, 테두리만 표시

## 개인정보

- 서버와 계정 없음
- 사진과 기록은 기기에만 저장
- 라벨 인식과 술 검색 모두 기기 안에서 처리

## 실행 방법

요구 사항: Xcode 27, iOS 27 이상

1. `Sulkkoji.xcodeproj` 열기
2. 시뮬레이터 선택 후 실행
3. 실제 기기 설치 시 Signing & Capabilities에서 Team과 Bundle Identifier 변경

예시 데이터: Scheme 환경 변수에 `SEED_COUNT=9` 추가 (디버그 빌드 전용, 저장된 기록에 영향 없음)

## 기술 구성

| 항목 | 내용 |
| --- | --- |
| UI | SwiftUI |
| 저장 | SwiftData |
| 라벨 인식 | Vision 글자 인식, 규칙 해석, 온디바이스 AI 보정(지원 기기) |
| 그림 | Aseprite 원본(`Art/`), 카드와 병은 앱에서 합성 |
| 외부 라이브러리 | 없음 |

## 폴더 구조

```
Sulkkoji/
  Home/      꽂이, 화면 이동
  Shelf/     선반, 정렬
  Search/    술 목록, 검색
  Detail/    상세 화면
  Record/    카메라, 기록 입력, 재시음 기록
  Label/     라벨 인식
  Design/    도트 그림, 공통 버튼
  Model/     데이터 모델
```

술 목록 수정: `Sulkkoji/Search/catalog.txt`에 `이름|영어 이름|지역|품종 또는 숙성 연수|다른 이름` 형식으로 한 줄씩 추가
