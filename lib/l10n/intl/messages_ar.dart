// 阿拉伯语：常用词条覆盖，其余回退到英文消息表
import 'package:intl/message_lookup_by_library.dart';

import 'messages_en.dart' as en;

final messages = MessageLookup();

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'ar';

  static String nullTip(label) => 'لا يوجد $label بعد';

  @override
  Map<String, Function> get messages => {
    ...en.messages.messages,
    'about': MessageLookupByLibrary.simpleMessage('حول'),
    'cancel': MessageLookupByLibrary.simpleMessage('إلغاء'),
    'confirm': MessageLookupByLibrary.simpleMessage('تأكيد'),
    'connected': MessageLookupByLibrary.simpleMessage('متصل'),
    'connecting': MessageLookupByLibrary.simpleMessage('جارٍ الاتصال...'),
    'connections': MessageLookupByLibrary.simpleMessage('الاتصالات'),
    'dashboard': MessageLookupByLibrary.simpleMessage('لوحة التحكم'),
    'days': MessageLookupByLibrary.simpleMessage('أيام'),
    'defaultText': MessageLookupByLibrary.simpleMessage('افتراضي'),
    'desc': MessageLookupByLibrary.simpleMessage(
      'فريق خارجي، علامة تجارية عريقة منذ عشر سنوات وجديرة بالثقة. عقد عالية السرعة في عدة بلدان، تستحق ذلك بالفعل.',
    ),
    'delayTest': MessageLookupByLibrary.simpleMessage('اختبار السرعة'),
    'vipExpiredAutoDisconnect': MessageLookupByLibrary.simpleMessage('VIP expired, connection closed automatically'),
    'trafficLimitAutoDisconnect': MessageLookupByLibrary.simpleMessage('Traffic limit reached, connection closed automatically'),
    'direct': MessageLookupByLibrary.simpleMessage('مباشر'),
    'global': MessageLookupByLibrary.simpleMessage('عام'),
    'home': MessageLookupByLibrary.simpleMessage('الرئيسية'),
    'infiniteTime': MessageLookupByLibrary.simpleMessage('دائم'),
    'language': MessageLookupByLibrary.simpleMessage('اللغة'),
    'logs': MessageLookupByLibrary.simpleMessage('السجلات'),
    'mine': MessageLookupByLibrary.simpleMessage('حسابي'),
    'none': MessageLookupByLibrary.simpleMessage('لا شيء'),
    'nullTip': nullTip,
    'profiles': MessageLookupByLibrary.simpleMessage('الملفات'),
    'proxies': MessageLookupByLibrary.simpleMessage('الخوادم الوكيلة'),
    'proxyGroup': MessageLookupByLibrary.simpleMessage('مجموعة الوكيل'),
    'requests': MessageLookupByLibrary.simpleMessage('الطلبات'),
    'resources': MessageLookupByLibrary.simpleMessage('الموارد'),
    'rule': MessageLookupByLibrary.simpleMessage('قاعدة'),
    'search': MessageLookupByLibrary.simpleMessage('بحث'),
    'theme': MessageLookupByLibrary.simpleMessage('المظهر'),
    'tip': MessageLookupByLibrary.simpleMessage('تلميح'),
    'tools': MessageLookupByLibrary.simpleMessage('الأدوات'),
    'en': MessageLookupByLibrary.simpleMessage('الإنجليزية'),
    'ja': MessageLookupByLibrary.simpleMessage('اليابانية'),
    'ru': MessageLookupByLibrary.simpleMessage('الروسية'),
    'zh_CN': MessageLookupByLibrary.simpleMessage('الصينية المبسطة'),
  };
}
