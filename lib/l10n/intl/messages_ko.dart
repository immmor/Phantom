// 韩语：常用词条覆盖，其余回退到英文消息表
import 'package:intl/message_lookup_by_library.dart';

import 'messages_en.dart' as en;

final messages = MessageLookup();

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'ko';

  static String nullTip(label) => '아직 $label이(가) 없습니다';

  @override
  Map<String, Function> get messages => {
    ...en.messages.messages,
    'about': MessageLookupByLibrary.simpleMessage('정보'),
    'cancel': MessageLookupByLibrary.simpleMessage('취소'),
    'confirm': MessageLookupByLibrary.simpleMessage('확인'),
    'connected': MessageLookupByLibrary.simpleMessage('연결됨'),
    'connecting': MessageLookupByLibrary.simpleMessage('연결 중...'),
    'connections': MessageLookupByLibrary.simpleMessage('연결'),
    'dashboard': MessageLookupByLibrary.simpleMessage('대시보드'),
    'days': MessageLookupByLibrary.simpleMessage('일'),
    'defaultText': MessageLookupByLibrary.simpleMessage('기본값'),
    'desc': MessageLookupByLibrary.simpleMessage(
      '해외 팀, 10년 전통의 신뢰할 수 있는 브랜드입니다. 여러 국가의 고속 노드를 보유하고 있어 충분히 추천할 만합니다.',
    ),
    'delayTest': MessageLookupByLibrary.simpleMessage('속도 테스트'),
    'vipExpiredAutoDisconnect': MessageLookupByLibrary.simpleMessage('VIP expired, connection closed automatically'),
    'trafficLimitAutoDisconnect': MessageLookupByLibrary.simpleMessage('Traffic limit reached, connection closed automatically'),
    'direct': MessageLookupByLibrary.simpleMessage('직접'),
    'global': MessageLookupByLibrary.simpleMessage('전역'),
    'home': MessageLookupByLibrary.simpleMessage('홈'),
    'infiniteTime': MessageLookupByLibrary.simpleMessage('영구'),
    'language': MessageLookupByLibrary.simpleMessage('언어'),
    'logs': MessageLookupByLibrary.simpleMessage('로그'),
    'mine': MessageLookupByLibrary.simpleMessage('내 정보'),
    'none': MessageLookupByLibrary.simpleMessage('없음'),
    'nullTip': nullTip,
    'profiles': MessageLookupByLibrary.simpleMessage('프로필'),
    'proxies': MessageLookupByLibrary.simpleMessage('프록시'),
    'proxyGroup': MessageLookupByLibrary.simpleMessage('프록시 그룹'),
    'requests': MessageLookupByLibrary.simpleMessage('요청'),
    'resources': MessageLookupByLibrary.simpleMessage('리소스'),
    'rule': MessageLookupByLibrary.simpleMessage('규칙'),
    'search': MessageLookupByLibrary.simpleMessage('검색'),
    'theme': MessageLookupByLibrary.simpleMessage('테마'),
    'tip': MessageLookupByLibrary.simpleMessage('팁'),
    'tools': MessageLookupByLibrary.simpleMessage('도구'),
    'en': MessageLookupByLibrary.simpleMessage('영어'),
    'ja': MessageLookupByLibrary.simpleMessage('일본어'),
    'ru': MessageLookupByLibrary.simpleMessage('러시아어'),
    'zh_CN': MessageLookupByLibrary.simpleMessage('간체 중국어'),
  };
}
