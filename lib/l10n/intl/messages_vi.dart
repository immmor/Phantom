// 越南语：常用词条覆盖，其余回退到英文消息表
import 'package:intl/message_lookup_by_library.dart';

import 'messages_en.dart' as en;

final messages = MessageLookup();

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'vi';

  static String nullTip(label) => 'Chưa có $label';

  @override
  Map<String, Function> get messages => {
    ...en.messages.messages,
    'about': MessageLookupByLibrary.simpleMessage('Giới thiệu'),
    'cancel': MessageLookupByLibrary.simpleMessage('Hủy'),
    'confirm': MessageLookupByLibrary.simpleMessage('Xác nhận'),
    'connected': MessageLookupByLibrary.simpleMessage('Đã kết nối'),
    'connecting': MessageLookupByLibrary.simpleMessage('Đang kết nối...'),
    'connections': MessageLookupByLibrary.simpleMessage('Kết nối'),
    'dashboard': MessageLookupByLibrary.simpleMessage('Bảng điều khiển'),
    'days': MessageLookupByLibrary.simpleMessage('Ngày'),
    'defaultText': MessageLookupByLibrary.simpleMessage('Mặc định'),
    'desc': MessageLookupByLibrary.simpleMessage(
      'Đội ngũ nước ngoài, thương hiệu mười năm đáng tin cậy. Sở hữu nhiều nút tốc độ cao tại nhiều quốc gia, thật sự đáng để sở hữu.',
    ),
    'delayTest': MessageLookupByLibrary.simpleMessage('Kiểm tra tốc độ'),
    'vipExpiredAutoDisconnect': MessageLookupByLibrary.simpleMessage('VIP expired, connection closed automatically'),
    'trafficLimitAutoDisconnect': MessageLookupByLibrary.simpleMessage('Traffic limit reached, connection closed automatically'),
    'direct': MessageLookupByLibrary.simpleMessage('Trực tiếp'),
    'global': MessageLookupByLibrary.simpleMessage('Toàn cục'),
    'home': MessageLookupByLibrary.simpleMessage('Trang chủ'),
    'infiniteTime': MessageLookupByLibrary.simpleMessage('Vĩnh viễn'),
    'language': MessageLookupByLibrary.simpleMessage('Ngôn ngữ'),
    'logs': MessageLookupByLibrary.simpleMessage('Nhật ký'),
    'mine': MessageLookupByLibrary.simpleMessage('Cá nhân'),
    'none': MessageLookupByLibrary.simpleMessage('Không có'),
    'nullTip': nullTip,
    'profiles': MessageLookupByLibrary.simpleMessage('Cấu hình'),
    'proxies': MessageLookupByLibrary.simpleMessage('Proxy'),
    'proxyGroup': MessageLookupByLibrary.simpleMessage('Nhóm proxy'),
    'requests': MessageLookupByLibrary.simpleMessage('Yêu cầu'),
    'resources': MessageLookupByLibrary.simpleMessage('Tài nguyên'),
    'rule': MessageLookupByLibrary.simpleMessage('Quy tắc'),
    'search': MessageLookupByLibrary.simpleMessage('Tìm kiếm'),
    'theme': MessageLookupByLibrary.simpleMessage('Chủ đề'),
    'tip': MessageLookupByLibrary.simpleMessage('Mẹo'),
    'tools': MessageLookupByLibrary.simpleMessage('Công cụ'),
    'en': MessageLookupByLibrary.simpleMessage('Tiếng Anh'),
    'ja': MessageLookupByLibrary.simpleMessage('Tiếng Nhật'),
    'ru': MessageLookupByLibrary.simpleMessage('Tiếng Nga'),
    'zh_CN': MessageLookupByLibrary.simpleMessage('Tiếng Trung giản thể'),
  };
}
