import 'package:fl_clash/l10n/l10n.dart';
import 'package:intl/intl.dart';

final appLocalizations = AppLocalizations.current;

/// 尚未进入 ARB 的文案，顺序：[zh, en, ja, ru, ko, es, vi, ar]
const _extra = <String, List<String>>{
  'needLogin': ['请先登录再使用连接功能', 'Please log in before connecting', '接続する前にログインしてください', 'Войдите перед подключением', '연결하기 전에 로그인하세요', 'Inicia sesión antes de conectarte', 'Vui lòng đăng nhập trước khi kết nối', 'سجّل الدخول قبل الاتصال'],
  'goLogin': ['去登录', 'Log in', 'ログインする', 'Войти', '로그인하기', 'Iniciar sesión', 'Đăng nhập', 'تسجيل الدخول'],
  'secureNetwork': ['安全网络', 'Secure network', 'セキュアネットワーク', 'Безопасная сеть', '안전한 네트워크', 'Red segura', 'Mạng an toàn', 'شبكة آمنة'],
  'notConnected': ['未连接', 'Disconnected', '未接続', 'Не подключено', '연결 끊김', 'Desconectado', 'Chưa kết nối', 'غير متصل'],
  'proxiesBrand': ['代理节点', 'Proxies', 'プロキシノード', 'Прокси-узлы', '프록시 노드', 'Proxies', 'Nút proxy', 'الخوادم الوكيلة'],
  'accountBrand': ['我的账户', 'My account', 'マイアカウント', 'Мой аккаунт', '내 계정', 'Mi cuenta', 'Tài khoản của tôi', 'حسابي'],
  'refreshUserInfo': ['刷新用户信息', 'Refresh user info', 'ユーザー情報を更新', 'Обновить данные пользователя', '사용자 정보 새로고침', 'Actualizar datos del usuario', 'Làm mới thông tin người dùng', 'تحديث بيانات المستخدم'],
  'clearCache': ['清除缓存', 'Clear cache', 'キャッシュを消去', 'Очистить кэш', '캐시 지우기', 'Borrar caché', 'Xóa bộ nhớ đệm', 'مسح الذاكرة المؤقتة'],
  'currentCache': ['当前缓存内容：', 'Current cache:', '現在のキャッシュ：', 'Текущий кэш:', '현재 캐시:', 'Caché actual:', 'Bộ nhớ đệm hiện tại:', 'الذاكرة المؤقتة الحالية:'],
  'clearCacheDesc': ['清除缓存不会删除您的配置和账户数据。', 'Clearing the cache will not delete your configuration or account data.', 'キャッシュを消去しても設定やアカウントデータは削除されません。', 'Очистка кэша не удалит ваши настройки или данные аккаунта.', '캐시를 지워도 설정이나 계정 데이터는 삭제되지 않습니다.', 'Borrar la caché no eliminará su configuración ni los datos de la cuenta.', 'Xóa bộ nhớ đệm sẽ không xóa cấu hình hoặc dữ liệu tài khoản của bạn.', 'مسح الذاكرة المؤقتة لن يحذف إعداداتك أو بيانات حسابك.'],
  'confirmClear': ['确定清除', 'Clear', '消去する', 'Очистить', '지우기', 'Borrar', 'Xóa', 'مسح'],
  'cacheCleared': ['缓存已清除', 'Cache cleared', 'キャッシュを消去しました', 'Кэш очищен', '캐시를 지웠습니다', 'Caché borrada', 'Đã xóa bộ nhớ đệm', 'تم مسح الذاكرة المؤقتة'],
  'uploadTraffic': ['上传', 'Upload', 'アップロード', 'Загрузка', '업로드', 'Subir', 'Tải lên', 'رفع'],
  'downloadTraffic': ['下载', 'Download', 'ダウンロード', 'Скачивание', '다운로드', 'Descargar', 'Tải xuống', 'تنزيل'],
  'totalTraffic': ['总流量', 'Total traffic', '総トラフィック', 'Общий трафик', '총 트래픽', 'Tráfico total', 'Tổng lưu lượng', 'إجمالي البيانات'],
  'lastLoginTime': ['上次登录时间', 'Last login', '最終ログイン', 'Последний вход', '마지막 로그인', 'Último inicio de sesión', 'Lần đăng nhập trước', 'آخر تسجيل دخول'],
  'lastCheckInTime': ['上次签到时间', 'Last check-in', '最終チェックイン', 'Последняя отметка', '마지막 체크인', 'Último check-in', 'Lần điểm danh trước', 'آخر تسجيل حضور'],
  'login': ['登录', 'Log in', 'ログイン', 'Войти', '로그인', 'Iniciar sesión', 'Đăng nhập', 'تسجيل الدخول'],
  'logout': ['退出', 'Log out', 'ログアウト', 'Выйти', '로그아웃', 'Cerrar sesión', 'Đăng xuất', 'تسجيل الخروج'],
  'confirmLogoutTitle': ['确认退出', 'Confirm logout', 'ログアウトの確認', 'Подтверждение выхода', '로그아웃 확인', 'Confirmar cierre de sesión', 'Xác nhận đăng xuất', 'تأكيد تسجيل الخروج'],
  'confirmLogoutBody': ['确定要退出登录吗？', 'Are you sure you want to log out?', 'ログアウトしてもよろしいですか？', 'Вы уверены, что хотите выйти?', '로그아웃하시겠습니까?', '¿Seguro que quieres cerrar sesión?', 'Bạn có chắc muốn đăng xuất không?', 'هل أنت متأكد من تسجيل الخروج؟'],
  'logoutButton': ['退出', 'Log out', 'ログアウト', 'Выйти', '로그아웃', 'Salir', 'Thoát', 'خروج'],
  'notLoggedIn': ['未登录', 'Not logged in', '未ログイン', 'Не вошли', '로그인하지 않음', 'Sesión no iniciada', 'Chưa đăng nhập', 'غير مسجل الدخول'],
  'userNotLoggedIn': ['用户未登录', 'User not logged in', 'ユーザーがログインしていません', 'Пользователь не вошёл', '사용자가 로그인하지 않았습니다', 'El usuario no ha iniciado sesión', 'Người dùng chưa đăng nhập', 'المستخدم غير مسجل الدخول'],
  'renewFailed': ['续费失败', 'Renewal failed', '更新に失敗しました', 'Не удалось продлить', '갱신 실패', 'Error al renovar', 'Gia hạn thất bại', 'فشل التجديد'],
  'networkError': ['网络错误', 'Network error', 'ネットワークエラー', 'Ошибка сети', '네트워크 오류', 'Error de red', 'Lỗi mạng', 'خطأ في الشبكة'],
  'recharge': ['充值', 'Recharge', 'チャージ', 'Пополнить', '충전', 'Recargar', 'Nạp tiền', 'شحن'],
  'confirmRenew': ['确认续费', 'Confirm renewal', '更新を確認', 'Подтвердить продление', '갱신 확인', 'Confirmar renovación', 'Xác nhận gia hạn', 'تأكيد التجديد'],
  'renewConfirm': ['确定要{action}{plan}吗？', 'Are you sure you want to {action} {plan}?', '{plan}を{action}してもよろしいですか？', 'Вы уверены, что хотите {action} {plan}?', '{plan}을 {action}하시겠습니까?', '¿Seguro que quieres {action} {plan}?', 'Bạn có chắc muốn {action} {plan} không?', 'هل أنت متأكد من {action} {plan}؟'],
  'activate': ['开通', 'Activate', '有効化', 'Активировать', '활성화', 'Activar', 'Kích hoạt', 'تفعيل'],
  'annual': ['年付', 'Annual', '年払い', 'Годовой', '연간', 'Anual', 'Hàng năm', 'سنوي'],
  'monthly': ['月付', 'Monthly', '月払い', 'Месячный', '월간', 'Mensual', 'Hàng tháng', 'شهري'],
  'renewSuccess': ['续费成功', 'Renewal successful', '更新しました', 'Продлено', '갱신 완료', 'Renovación completada', 'Gia hạn thành công', 'تم التجديد'],
  'activateSuccess': ['开通成功', 'Activated', '有効化しました', 'Активировано', '활성화 완료', 'Activado', 'Đã kích hoạt', 'تم التفعيل'],
  'normal': ['普通', 'Standard', '一般', 'Обычный', '일반', 'Estándar', 'Thường', 'عادي'],
  'checkIn': ['签到', 'Check in', 'チェックイン', 'Отметиться', '체크인', 'Check-in', 'Điểm danh', 'تسجيل الحضور'],
  'checkingIn': ['签到中...', 'Checking in...', 'チェックイン中...', 'Отметка...', '체크인 중...', 'Registrando...', 'Đang điểm danh...', 'جارٍ تسجيل الحضور...'],
  'checkedIn': ['已签到', 'Checked in', 'チェックイン済み', 'Отмечено', '체크인 완료', 'Ya registrado', 'Đã điểm danh', 'تم تسجيل الحضور'],
  'checkInLaterFailed': ['签到失败，请稍后重试', 'Check-in failed, please try again later', 'チェックインに失敗しました。しばらくしてから再試行してください', 'Не удалось отметиться, попробуйте позже', '체크인 실패, 나중에 다시 시도하세요', 'Error en el check-in, inténtalo más tarde', 'Điểm danh thất bại, vui lòng thử lại sau', 'فشل تسجيل الحضور، يُرجى المحاولة لاحقًا'],
  'checkInSuccess': ['签到成功，免费节点已更新', 'Check-in successful, free nodes updated', 'チェックイン成功、無料ノードを更新しました', 'Отметка выполнена, бесплатные узлы обновлены', '체크인 완료, 무료 노드가 업데이트되었습니다', 'Check-in correcto, nodos gratuitos actualizados', 'Điểm danh thành công, các nút miễn phí đã được cập nhật', 'تم تسجيل الحضور، تم تحديث العقد المجانية'],
  'checkInNetworkFailed': ['签到失败，请检查网络后重试', 'Check-in failed, check your network and try again', 'チェックインに失敗しました。ネットワークを確認して再試行してください', 'Не удалось отметиться, проверьте сеть и попробуйте снова', '체크인 실패, 네트워크를 확인하고 다시 시도하세요', 'Error en el check-in, revisa tu red e inténtalo de nuevo', 'Điểm danh thất bại, hãy kiểm tra mạng và thử lại', 'فشل تسجيل الحضور، تحقق من الشبكة وأعد المحاولة'],
  'free': ['免费', 'Free', '無料', 'Бесплатно', '무료', 'Gratis', 'Miễn phí', 'مجاني'],
  'messageNotice': ['消息通知', 'Notifications', 'お知らせ', 'Уведомления', '알림', 'Notificaciones', 'Thông báo', 'الإشعارات'],
  'refreshMessages': ['刷新通知', 'Refresh notifications', 'お知らせを更新', 'Обновить уведомления', '알림 새로고침', 'Actualizar notificaciones', 'Làm mới thông báo', 'تحديث الإشعارات'],
  'markAllRead': ['全部已读', 'Mark all read', 'すべて既読', 'Отметить все прочитанными', '모두 읽음', 'Marcar todo como leído', 'Đánh dấu tất cả đã đọc', 'تعليم الكل كمقروء'],
  'markReadFailed': ['标记已读失败，请重试', 'Failed to mark as read, please retry', '既読に失敗しました。再試行してください', 'Не удалось отметить как прочитанное, попробуйте снова', '읽음 처리 실패, 다시 시도하세요', 'No se pudo marcar como leído, inténtalo de nuevo', 'Không thể đánh dấu đã đọc, hãy thử lại', 'فشل التعليم كمقروء، يُرجى المحاولة مرة أخرى'],
  'noMessages': ['暂无消息', 'No messages', 'お知らせはありません', 'Нет сообщений', '알림이 없습니다', 'No hay mensajes', 'Không có thông báo', 'لا توجد رسائل'],
  'loadFailed': ['加载失败：', 'Load failed: ', '読み込みに失敗：', 'Ошибка загрузки: ', '불러오기 실패: ', 'Error al cargar: ', 'Tải thất bại: ', 'فشل التحميل: '],
  'traffic': ['流量', 'Traffic', 'トラフィック', 'Трафик', '트래픽', 'Tráfico', 'Lưu lượng', 'البيانات'],
  'freeDailyTraffic': ['免费节点流量', 'Free node traffic', '無料ノードのトラフィック', 'Трафик бесплатных узлов', '무료 노드 트래픽', 'Tráfico de nodos gratuitos', 'Lưu lượng nút miễn phí', 'بيانات العقدة المجانية'],
  'vipTraffic': ['VIP节点流量', 'VIP node traffic', 'VIPノードのトラフィック', 'Трафик VIP-узлов', 'VIP 노드 트래픽', 'Tráfico de nodos VIP', 'Lưu lượng nút VIP', 'بيانات عقدة VIP'],
  'freeTrafficResetHint': ['每日 0 点自动重置', 'Resets daily at midnight', '毎日0時にリセット', 'Сбрасывается ежедневно в 0:00', '매일 0시에 자동 초기화', 'Se reinicia a diario a las 0:00', 'Tự động đặt lại lúc 0h mỗi ngày', 'يُعاد التعيين يوميًا عند منتصف الليل'],
  'freeTrafficLimitReached': ['今日免费流量已用完，已自动断开连接', 'Daily free traffic used up. Disconnected.', '本日の無料トラフィックを使い切りました。切断しました。', 'Дневной бесплатный трафик исчерпан. Соединение разорвано.', '오늘의 무료 트래픽을 모두 사용하여 연결을 끊었습니다.', 'Se agotó el tráfico gratuito diario. Conexión cerrada.', 'Đã dùng hết lưu lượng miễn phí hôm nay. Đã ngắt kết nối.', 'تم استهلاك البيانات المجانية اليومية. تم قطع الاتصال.'],
  'freeTrafficSwitchedToVip': ['今日免费流量已用完，已自动切换到 VIP 节点', 'Daily free traffic used up. Switched to VIP nodes.', '本日の無料トラフィックを使い切ったため、VIPノードに切り替えました。', 'Дневной бесплатный трафик исчерпан. Переключено на VIP-узлы.', '오늘의 무료 트래픽을 모두 사용하여 VIP 노드로 전환했습니다.', 'Se agotó el tráfico gratuito diario. Cambiado a nodos VIP.', 'Đã dùng hết lưu lượng miễn phí hôm nay. Đã chuyển sang nút VIP.', 'تم استهلاك البيانات المجانية اليومية. تم التبديل إلى عقد VIP.'],
  'renew': ['续费', 'Renew', '更新', 'Продлить', '갱신', 'Renovar', 'Gia hạn', 'تجديد'],
  'vipMember': ['VIP 会员', 'VIP member', 'VIP会員', 'VIP-участник', 'VIP 회원', 'Miembro VIP', 'Thành viên VIP', 'عضو VIP'],
  'autoRenew': ['自动续费', 'Auto-renew', '自動更新', 'Автопродление', '자동 갱신', 'Renovación automática', 'Gia hạn tự động', 'التجديد التلقائي'],
  'autoRenewEnabled': ['已开启', 'On', 'オン', 'Включено', '켜짐', 'Activada', 'Đã bật', 'مفعّل'],
  'autoRenewDisabled': ['已关闭', 'Off', 'オフ', 'Выключено', '꺼짐', 'Desactivada', 'Đã tắt', 'معطّل'],
  'normalUser': ['普通用户', 'Standard user', '一般ユーザー', 'Обычный пользователь', '일반 사용자', 'Usuario estándar', 'Người dùng thường', 'مستخدم عادي'],
  'balance': ['余额', 'Balance', '残高', 'Баланс', '잔액', 'Saldo', 'Số dư', 'الرصيد'],
  'vipRemaining': ['VIP 剩余', 'VIP remaining', 'VIP残り', 'Остаток VIP', 'VIP 남은 기간', 'VIP restante', 'VIP còn lại', 'المتبقي من VIP'],
  'vip': ['VIP', 'VIP', 'VIP', 'VIP', 'VIP', 'VIP', 'VIP', 'VIP'],
  'deviceInfo': ['设备信息', 'Device info', 'デバイス情報', 'Информация об устройстве', '기기 정보', 'Información del dispositivo', 'Thông tin thiết bị', 'معلومات الجهاز'],
  'deviceInfoFailed': ['获取设备信息失败：', 'Failed to get device info: ', 'デバイス情報の取得に失敗：', 'Не удалось получить информацию об устройстве: ', '기기 정보를 가져오지 못했습니다: ', 'Error al obtener información del dispositivo: ', 'Lấy thông tin thiết bị thất bại: ', 'فشل في الحصول على معلومات الجهاز: '],
  'connectedDevices': ['已连设备名', 'Connected devices', '接続デバイス名', 'Подключённые устройства', '연결된 기기', 'Dispositivos conectados', 'Thiết bị đã kết nối', 'الأجهزة المتصلة'],
  'noConnectedDevices': ['暂无已连接设备', 'No connected devices', '接続中のデバイスはありません', 'Нет подключённых устройств', '연결된 기기가 없습니다', 'No hay dispositivos conectados', 'Không có thiết bị đã kết nối', 'لا توجد أجهزة متصلة'],
  'unknownDevice': ['未知设备', 'Unknown device', '不明なデバイス', 'Неизвестное устройство', '알 수 없는 기기', 'Dispositivo desconocido', 'Thiết bị không xác định', 'جهاز غير معروف'],
  'lastReported': ['最后上报', 'Last reported', '最終報告', 'Последняя отправка', '마지막 보고', 'Último informe', 'Báo cáo gần nhất', 'آخر إبلاغ'],
  'deviceLimitReached': ['设备数已达上限，最多3台。', 'Device limit reached, max 3 devices.', 'デバイス数が上限に達しました。最大3台です。', 'Достигнут лимит устройств: максимум 3.', '기기 수가 상한에 도달했습니다. 최대 3대입니다.', 'Límite de dispositivos alcanzado: máximo 3.', 'Đã đạt giới hạn thiết bị, tối đa 3.', 'تم الوصول إلى حد الأجهزة، بحد أقصى 3.'],

  // 设备信息字段标签
  '系统': ['系统', 'System', 'システム', 'Система', '시스템', 'Sistema', 'Hệ thống', 'النظام'],
  'SDK': ['SDK', 'SDK', 'SDK', 'SDK', 'SDK', 'SDK', 'SDK', 'SDK'],
  '系统版本': ['系统版本', 'OS version', 'OSバージョン', 'Версия ОС', 'OS 버전', 'Versión del SO', 'Phiên bản hệ điều hành', 'إصدار النظام'],
  '安全补丁': ['安全补丁', 'Security patch', 'セキュリティパッチ', 'Патч безопасности', '보안 패치', 'Parche de seguridad', 'Bản vá bảo mật', 'تصحيح أمني'],
  'Codename': ['Codename', 'Codename', 'Codename', 'Codename', 'Codename', 'Codename', 'Codename', 'Codename'],
  'Incremental': ['Incremental', 'Incremental', 'Incremental', 'Incremental', 'Incremental', 'Incremental', 'Incremental', 'Incremental'],
  'BaseOS': ['BaseOS', 'BaseOS', 'BaseOS', 'BaseOS', 'BaseOS', 'BaseOS', 'BaseOS', 'BaseOS'],
  '设备型号': ['设备型号', 'Model', 'モデル', 'Модель', '기기 모델', 'Modelo', 'Mẫu thiết bị', 'طراز الجهاز'],
  '品牌': ['品牌', 'Brand', 'ブランド', 'Бренд', '브랜드', 'Marca', 'Thương hiệu', 'العلامة التجارية'],
  '制造商': ['制造商', 'Manufacturer', 'メーカー', 'Производитель', '제조사', 'Fabricante', 'Nhà sản xuất', 'الشركة المصنعة'],
  '硬件': ['硬件', 'Hardware', 'ハードウェア', 'Оборудование', '하드웨어', 'Hardware', 'Phần cứng', 'الأجهزة'],
  '产品': ['产品', 'Product', '製品', 'Продукт', '제품', 'Producto', 'Sản phẩm', 'المنتج'],
  '设备': ['设备', 'Device', 'デバイス', 'Устройство', '기기', 'Dispositivo', 'Thiết bị', 'الجهاز'],
  '设备名称': ['设备名称', 'Device name', 'デバイス名', 'Имя устройства', '기기 이름', 'Nombre del dispositivo', 'Tên thiết bị', 'اسم الجهاز'],
  '主板': ['主板', 'Board', 'マザーボード', 'Материнская плата', '메인보드', 'Placa base', 'Bo mạch chủ', 'اللوحة الأم'],
  'Bootloader': ['Bootloader', 'Bootloader', 'Bootloader', 'Bootloader', 'Bootloader', 'Bootloader', 'Bootloader', 'Bootloader'],
  'Android ID': ['Android ID', 'Android ID', 'Android ID', 'Android ID', 'Android ID', 'Android ID', 'Android ID', 'Android ID'],
  '指纹': ['指纹', 'Fingerprint', 'フィンガープリント', 'Отпечаток', '지문', 'Huella digital', 'Vân tay', 'البصمة'],
  '支持的ABI': ['支持的ABI', 'Supported ABIs', 'サポートABI', 'Поддерживаемые ABI', '지원 ABI', 'ABI compatibles', 'ABI được hỗ trợ', 'واجهات ABI المدعومة'],
  '32位ABI': ['32位ABI', '32-bit ABIs', '32ビットABI', '32-битные ABI', '32비트 ABI', 'ABI de 32 bits', 'ABI 32-bit', 'واجهات ABI 32 بت'],
  '64位ABI': ['64位ABI', '64-bit ABIs', '64ビットABI', '64-битные ABI', '64비트 ABI', 'ABI de 64 bits', 'ABI 64-bit', 'واجهات ABI 64 بت'],
  '物理设备': ['物理设备', 'Physical device', '物理デバイス', 'Физическое устройство', '물리 기기', 'Dispositivo físico', 'Thiết bị vật lý', 'جهاز فعلي'],
  '低内存设备': ['低内存设备', 'Low RAM device', '低メモリ端末', 'Устройство с малым ОЗУ', '저메모리 기기', 'Dispositivo con poca RAM', 'Thiết bị RAM thấp', 'جهاز ذو ذاكرة منخفضة'],
  'Type': ['Type', 'Type', 'Type', 'Type', 'Type', 'Type', 'Type', 'Type'],
  '主机': ['主机', 'Host', 'ホスト', 'Хост', '호스트', 'Host', 'Máy chủ', 'المضيف'],
  '显示': ['显示', 'Display', 'ディスプレイ', 'Дисплей', '디스플레이', 'Pantalla', 'Màn hình', 'الشاشة'],
  '标签': ['标签', 'Tags', 'タグ', 'Метки', '태그', 'Etiquetas', 'Thẻ', 'الوسوم'],
  '总磁盘': ['总磁盘', 'Total disk', '総ディスク', 'Всего на диске', '총 디스크', 'Disco total', 'Tổng dung lượng đĩa', 'إجمالي القرص'],
  '可用磁盘': ['可用磁盘', 'Free disk', '空きディスク', 'Свободно на диске', '사용 가능 디스크', 'Disco libre', 'Dung lượng trống', 'المساحة المتاحة'],
  '物理内存': ['物理内存', 'Physical RAM', '物理メモリ', 'Физическая память', '물리 메모리', 'RAM física', 'RAM vật lý', 'الذاكرة الفعلية'],
  '可用内存': ['可用内存', 'Available RAM', '空きメモリ', 'Доступная память', '사용 가능 메모리', 'RAM disponible', 'RAM khả dụng', 'الذاكرة المتاحة'],
  '系统名称': ['系统名称', 'OS name', 'OS名', 'Название ОС', 'OS 이름', 'Nombre del SO', 'Tên hệ điều hành', 'اسم النظام'],
  '标识符': ['标识符', 'Identifier', '識別子', 'Идентификатор', '식별자', 'Identificador', 'Định danh', 'المعرّف'],
  '机器标识': ['机器标识', 'Machine ID', 'マシンID', 'Идентификатор машины', '머신 ID', 'ID de máquina', 'ID máy', 'معرّف الجهاز'],
  '节点': ['节点', 'Node', 'ノード', 'Узел', '노드', 'Nodo', 'Nút', 'العقدة'],
  '发布版本': ['发布版本', 'Release', 'リリース', 'Релиз', '릴리스', 'Versión de lanzamiento', 'Bản phát hành', 'الإصدار'],
  '系统类型': ['系统类型', 'OS type', 'OSタイプ', 'Тип ОС', 'OS 유형', 'Tipo de SO', 'Loại hệ điều hành', 'نوع النظام'],
  '版本号': ['版本号', 'Version', 'バージョン', 'Версия', '버전', 'Versión', 'Phiên bản', 'الإصدار'],
  '系统发布': ['系统发布', 'OS release', 'OSリリース', 'Выпуск ОС', 'OS 릴리스', 'Versión del SO', 'Bản phát hành hệ điều hành', 'إصدار النظام'],
  '内核版本': ['内核版本', 'Kernel version', 'カーネルバージョン', 'Версия ядра', '커널 버전', 'Versión del kernel', 'Phiên bản kernel', 'إصدار النواة'],
  '电脑名称': ['电脑名称', 'Computer name', 'コンピューター名', 'Имя компьютера', '컴퓨터 이름', 'Nombre del equipo', 'Tên máy tính', 'اسم الكمبيوتر'],
  '主机名': ['主机名', 'Host name', 'ホスト名', 'Имя хоста', '호스트 이름', 'Nombre de host', 'Tên máy chủ', 'اسم المضيف'],
  '架构': ['架构', 'Architecture', 'アーキテクチャ', 'Архитектура', '아키텍처', 'Arquitectura', 'Kiến trúc', 'البنية'],
  '型号': ['型号', 'Model', 'モデル', 'Модель', '모델', 'Modelo', 'Mẫu', 'الطراز'],
  '型号名称': ['型号名称', 'Model name', 'モデル名', 'Название модели', '모델 이름', 'Nombre del modelo', 'Tên mẫu', 'اسم الطراز'],
  '活动CPU': ['活动CPU', 'Active CPUs', 'アクティブCPU', 'Активные CPU', '활성 CPU', 'CPU activos', 'CPU hoạt động', 'وحدات CPU النشطة'],
  'CPU频率': ['CPU频率', 'CPU frequency', 'CPU周波数', 'Частота CPU', 'CPU 주파수', 'Frecuencia de CPU', 'Tần số CPU', 'تردد المعالج'],
  '内存': ['内存', 'Memory', 'メモリ', 'Память', '메모리', 'Memoria', 'Bộ nhớ', 'الذاكرة'],
  '系统GUID': ['系统GUID', 'System GUID', 'システムGUID', 'GUID системы', '시스템 GUID', 'GUID del sistema', 'GUID hệ thống', 'معرّف النظام'],
  '显示版本': ['显示版本', 'Display version', '表示バージョン', 'Версия отображения', '표시 버전', 'Versión de pantalla', 'Phiên bản hiển thị', 'إصدار العرض'],
  '发布ID': ['发布ID', 'Release ID', 'リリースID', 'ID выпуска', '릴리스 ID', 'ID de lanzamiento', 'ID bản phát hành', 'معرّف الإصدار'],
  '产品名称': ['产品名称', 'Product name', '製品名', 'Название продукта', '제품 이름', 'Nombre del producto', 'Tên sản phẩm', 'اسم المنتج'],
  '版本ID': ['版本ID', 'Edition ID', 'エディションID', 'ID редакции', '에디션 ID', 'ID de edición', 'ID phiên bản', 'معرّف الإصدار'],
  'CSD': ['CSD', 'CSD', 'CSD', 'CSD', 'CSD', 'CSD', 'CSD', 'CSD'],
  '平台ID': ['平台ID', 'Platform ID', 'プラットフォームID', 'ID платформы', '플랫폼 ID', 'ID de plataforma', 'ID nền tảng', 'معرّف المنصة'],
  '产品类型': ['产品类型', 'Product type', '製品タイプ', 'Тип продукта', '제품 유형', 'Tipo de producto', 'Loại sản phẩm', 'نوع المنتج'],
  'BuildLab': ['BuildLab', 'BuildLab', 'BuildLab', 'BuildLab', 'BuildLab', 'BuildLab', 'BuildLab', 'BuildLab'],
  'BuildLabEx': ['BuildLabEx', 'BuildLabEx', 'BuildLabEx', 'BuildLabEx', 'BuildLabEx', 'BuildLabEx', 'BuildLabEx', 'BuildLabEx'],
  '用户名': ['用户名', 'User name', 'ユーザー名', 'Имя пользователя', '사용자 이름', 'Nombre de usuario', 'Tên người dùng', 'اسم المستخدم'],
  '设备ID': ['设备ID', 'Device ID', 'デバイスID', 'ID устройства', '기기 ID', 'ID del dispositivo', 'ID thiết bị', 'معرّف الجهاز'],
  '产品ID': ['产品ID', 'Product ID', 'プロダクトID', 'ID продукта', '제품 ID', 'ID del producto', 'ID sản phẩm', 'معرّف المنتج'],
  'CPU核数': ['CPU核数', 'CPU cores', 'CPUコア数', 'Ядер CPU', 'CPU 코어 수', 'Núcleos de CPU', 'Số lõi CPU', 'عدد أنوية المعالج'],
  '系统内存': ['系统内存', 'System memory', 'システムメモリ', 'Память системы', '시스템 메모리', 'Memoria del sistema', 'Bộ nhớ hệ thống', 'ذاكرة النظام'],
  '服务包主版本': ['服务包主版本', 'Service pack major', 'サービスパックメジャー', 'Основная версия пакета обновления', '서비스 팩 주 버전', 'Versión principal del service pack', 'Phiên bản chính của gói dịch vụ', 'الإصدار الرئيسي لحزمة الخدمة'],
  '服务包次版本': ['服务包次版本', 'Service pack minor', 'サービスパックマイナー', 'Дополнительная версия пакета обновления', '서비스 팩 부 버전', 'Versión secundaria del service pack', 'Phiên bản phụ của gói dịch vụ', 'الإصدار الثانوي لحزمة الخدمة'],
  '套件掩码': ['套件掩码', 'Suite mask', 'スイートマスク', 'Маска набора', '스위트 마스크', 'Máscara de suite', 'Mặt nạ bộ tính năng', 'قناع الحزمة'],
  '注册所有者': ['注册所有者', 'Registered owner', '登録所有者', 'Зарегистрированный владелец', '등록된 소유자', 'Propietario registrado', 'Chủ sở hữu đã đăng ký', 'المالك المسجل'],
  '安装日期': ['安装日期', 'Install date', 'インストール日', 'Дата установки', '설치 날짜', 'Fecha de instalación', 'Ngày cài đặt', 'تاريخ التثبيت'],
  '发行版名称': ['发行版名称', 'Distribution name', 'ディストリビューション名', 'Название дистрибутива', '배포판 이름', 'Nombre de la distribución', 'Tên bản phân phối', 'اسم التوزيعة'],
  '发行版版本': ['发行版版本', 'Distribution version', 'ディストリビューションバージョン', 'Версия дистрибутива', '배포판 버전', 'Versión de la distribución', 'Phiên bản bản phân phối', 'إصدار التوزيعة'],
  'ID': ['ID', 'ID', 'ID', 'ID', 'ID', 'ID', 'ID', 'ID'],
  'ID Like': ['ID Like', 'ID Like', 'ID Like', 'ID Like', 'ID Like', 'ID Like', 'ID Like', 'ID Like'],
  '变体': ['变体', 'Variant', 'バリアント', 'Вариант', '변형', 'Variante', 'Biến thể', 'المتغير'],
  '变体ID': ['变体ID', 'Variant ID', 'バリアントID', 'ID варианта', '변형 ID', 'ID de variante', 'ID biến thể', 'معرّف المتغير'],
  '美化名称': ['美化名称', 'Pretty name', '表示名', 'Красивое название', '멋진 이름', 'Nombre descriptivo', 'Tên hiển thị', 'الاسم المعروض'],
  '机器ID': ['机器ID', 'Machine ID', 'マシンID', 'ID машины', '머신 ID', 'ID de máquina', 'ID máy', 'معرّف الجهاز'],

  // 语言选择项显示名
  'ko': ['韩语', 'Korean', '韓国語', 'Корейский', '한국어', 'Coreano', 'Tiếng Hàn', 'الكورية'],
  'es': ['西班牙语', 'Spanish', 'スペイン語', 'Испанский', '스페인어', 'Español', 'Tiếng Tây Ban Nha', 'الإسبانية'],
  'vi': ['越南语', 'Vietnamese', 'ベトナム語', 'Вьетнамский', '베트남어', 'Vietnamita', 'Tiếng Việt', 'الفيتنامية'],
  'ar': ['阿拉伯语', 'Arabic', 'アラビア語', 'Арабский', '아랍어', 'Árabe', 'Tiếng Ả Rập', 'العربية'],
  'en': ['英语', 'English', '英語', 'Английский', '영어', 'Inglés', 'Tiếng Anh', 'الإنجليزية'],
  'ja': ['日语', 'Japanese', '日本語', 'Японский', '일본어', 'Japonés', 'Tiếng Nhật', 'اليابانية'],
  'ru': ['俄语', 'Russian', 'ロシア語', 'Русский', '러시아어', 'Ruso', 'Tiếng Nga', 'الروسية'],
  'zh_CN': ['简体中文', 'Simplified Chinese', '簡体字中国語', 'Упрощённый китайский', '간체 중국어', 'Chino simplificado', 'Tiếng Trung giản thể', 'الصينية المبسطة'],

  // 登录界面
  'usernameLabel': ['用户名', 'Username', 'ユーザー名', 'Имя пользователя', '사용자 이름', 'Nombre de usuario', 'Tên người dùng', 'اسم المستخدم'],
  'passwordLabel': ['密码', 'Password', 'パスワード', 'Пароль', '비밀번호', 'Contraseña', 'Mật khẩu', 'كلمة المرور'],
  'exit': ['退出', 'Exit', '終了', 'Выход', '종료', 'Salir', 'Thoát', 'خروج'],
  'loginEmptyFields': ['用户名和密码不能为空', 'Username and password cannot be empty', 'ユーザー名とパスワードを入力してください', 'Имя пользователя и пароль не могут быть пустыми', '사용자 이름과 비밀번호를 입력하세요', 'El usuario y la contraseña no pueden estar vacíos', 'Tên đăng nhập và mật khẩu không được để trống', 'لا يمكن أن يكون اسم المستخدم وكلمة المرور فارغين'],
  'loginMissingToken': ['登录响应异常：缺少 p_token', 'Invalid login response: missing p_token', 'ログイン応答が異常です：p_token がありません', 'Ошибка ответа входа: отсутствует p_token', '로그인 응답 오류: p_token이 없습니다', 'Respuesta de inicio de sesión no válida: falta p_token', 'Phản hồi đăng nhập bất thường: thiếu p_token', 'استجابة تسجيل الدخول غير صالحة: p_token مفقود'],
  'loginTokenParseFailed': ['登录响应异常：p_token 解析失败', 'Invalid login response: failed to parse p_token', 'ログイン応答が異常です：p_token を解析できません', 'Ошибка ответа входа: не удалось разобрать p_token', '로그인 응답 오류: p_token을 해석할 수 없습니다', 'Respuesta de inicio de sesión no válida: no se pudo analizar p_token', 'Phản hồi đăng nhập bất thường: không thể phân tích p_token', 'استجابة تسجيل الدخول غير صالحة: تعذّر تحليل p_token'],
  'loginFailed': ['登录失败', 'Login failed', 'ログインに失敗しました', 'Не удалось войти', '로그인 실패', 'Error al iniciar sesión', 'Đăng nhập thất bại', 'فشل تسجيل الدخول'],
  'loginError': ['登录出错：', 'Login error: ', 'ログインエラー：', 'Ошибка входа: ', '로그인 오류: ', 'Error de inicio de sesión: ', 'Lỗi đăng nhập: ', 'خطأ في تسجيل الدخول: '],
  'vipNodes': ['VIP节点', 'VIP node', 'VIPノード', 'VIP-узел', 'VIP 노드', 'Nodo VIP', 'Nút VIP', 'عقدة VIP'],
  'freeNodes': ['免费节点', 'Free node', '無料ノード', 'Бесплатный узел', '무료 노드', 'Nodo gratuito', 'Nút miễn phí', 'عقدة مجانية'],
  'vipRequiredTip': ['VIP 节点需开通会员后使用', 'VIP nodes require an active membership', 'VIPノードは会員登録後にご利用いただけます', 'VIP-узлы доступны после оформления подписки', 'VIP 노드는 멤버십 가입 후 사용할 수 있습니다', 'Los nodos VIP requieren una membresía activa', 'Nút VIP cần đăng ký hội viên để sử dụng', 'تتطلب عقد VIP تفعيل العضوية'],
  'goSubscribe': ['去开通', 'Subscribe', '登録する', 'Оформить', '가입하기', 'Suscribirse', 'Đăng ký', 'اشترك'],

  // 客服
  'customerSupport': ['客服', 'Support', 'サポート', 'Поддержка', '고객센터', 'Soporte', 'Hỗ trợ', 'الدعم'],
  'supportTitle': ['客服', 'Support', 'サポート', 'Поддержка', '고객센터', 'Soporte', 'Hỗ trợ', 'الدعم'],
  'supportWelcome': ['您好，请问有什么可以帮您？', 'Hello, how can we help you?', 'こんにちは。どのようなご用件でしょうか？', 'Здравствуйте! Чем мы можем помочь?', '안녕하세요. 무엇을 도와드릴까요?', 'Hola, ¿en qué podemos ayudarte?', 'Xin chào, chúng tôi có thể giúp gì cho bạn?', 'مرحبًا، كيف يمكننا مساعدتك؟'],
  'supportInputHint': ['请输入消息', 'Type a message', 'メッセージを入力', 'Введите сообщение', '메시지를 입력하세요', 'Escribe un mensaje', 'Nhập tin nhắn', 'اكتب رسالة'],

  // 流量包
  'trafficPack': ['流量包', 'Traffic packs', '流量パック', 'Пакеты трафика', '트래픽 패키지', 'Paquetes de tráfico', 'Gói lưu lượng', 'حزم البيانات'],
  'trafficResetTime': ['流量重置', 'Traffic reset', 'トラフィックリセット', 'Сброс трафика', '트래픽 초기화', 'Reinicio de tráfico', 'Đặt lại lưu lượng', 'إعادة تعيين البيانات'],
  'days': ['天', ' days', '日', ' дн.', '일', ' días', ' ngày', ' يوم'],
  'buyTrafficConfirm': ['确定购买 {name}，¥{price} 吗？', 'Buy {name} for ¥{price}?', '{name} を¥{price}で購入しますか？', 'Купить {name} за ¥{price}?', '{name}을(를) ¥{price}에 구매하시겠습니까?', '¿Comprar {name} por ¥{price}?', 'Mua {name} với ¥{price}?', 'هل تريد شراء {name} مقابل ¥{price}؟'],
  'trafficPackExpiryNote': ['流量包到期时间不超过 VIP', 'Traffic pack expiry will not exceed VIP validity', '流量パックの有効期限はVIPを超えません', 'Срок действия пакета трафика не превышает срок действия VIP', '트래픽 패키지 만료는 VIP 기간을 넘지 않습니다', 'La caducidad del paquete no supera la validez de VIP', 'Hạn gói lưu lượng không vượt quá thời hạn VIP', 'تنتهي صلاحية حزمة البيانات قبل أو مع انتهاء VIP'],
  'buyTrafficSuccess': ['流量包购买成功', 'Traffic pack purchased', '流量パックを購入しました', 'Пакет трафика куплен', '트래픽 패키지 구매 완료', 'Paquete de tráfico comprado', 'Đã mua gói lưu lượng', 'تم شراء حزمة البيانات'],
  'buyFailed': ['购买失败', 'Purchase failed', '購入に失敗しました', 'Не удалось купить', '구매 실패', 'Error en la compra', 'Mua thất bại', 'فشل الشراء'],
  'packRemaining': ['剩余 {v}GB', 'Remaining {v}GB', '残り {v}GB', 'Осталось {v} ГБ', '남은 {v}GB', 'Restante {v}GB', 'Còn lại {v}GB', 'المتبقي {v}GB'],
  'packExpiresOn': ['{date} 到期', 'Expires {date}', '{date} まで', 'Истекает {date}', '{date} 만료', 'Caduca {date}', 'Hết hạn {date}', 'ينتهي {date}'],

  // App 更新日志：服务端下发中文原文，本地按原文映射翻译
  'changelogVisual': ['视觉与交互体验优化', 'Visual and interaction experience improvements', '視覚と操作体験の改善', 'Улучшения внешнего вида и взаимодействия', '시각 및 상호작용 경험 개선', 'Mejoras visuales y de interacción', 'Cải thiện giao diện và trải nghiệm tương tác', 'تحسينات بصرية وتجربة استخدام'],
  'changelogFixes': ['修复已知问题', 'Fixed known issues', '既知の問題を修正', 'Исправлены известные проблемы', '알려진 문제 수정', 'Corrección de problemas conocidos', 'Sửa các lỗi đã biết', 'إصلاح المشكلات المعروفة'],

  // App 更新下载
  'downloadingUpdate': ['正在下载', 'Downloading', 'ダウンロード中', 'Загрузка', '다운로드 중', 'Descargando', 'Đang tải xuống', 'جارٍ التنزيل'],
  'restartUpdate': ['重启', 'Restart', '再起動', 'Перезапустить', '다시 시작', 'Reiniciar', 'Khởi động lại', 'إعادة التشغيل'],
  'dmgAppNotFound': ['DMG 中未找到安装包', 'Installer not found in DMG', 'DMG にインストーラーが見つかりません', 'Установщик не найден в DMG', 'DMG에서 설치 프로그램을 찾을 수 없습니다', 'No se encontró el instalador en el DMG', 'Không tìm thấy trình cài đặt trong DMG', 'لم يتم العثور على المُثبّت في DMG'],
  'downloadComplete': ['下载完成', 'Download complete', 'ダウンロード完了', 'Загрузка завершена', '다운로드 완료', 'Descarga completada', 'Tải xuống hoàn tất', 'اكتمل التنزيل'],
  'downloadFailed': ['下载失败：{error}', 'Download failed: {error}', 'ダウンロードに失敗しました：{error}', 'Ошибка загрузки: {error}', '다운로드 실패: {error}', 'Error al descargar: {error}', 'Tải xuống thất bại: {error}', 'فشل التنزيل: {error}'],
  'laterShort': ['稍后', 'Later', '後で', 'Позже', '나중에', 'Más tarde', 'Để sau', 'لاحقًا'],
  'reinstall': ['重装', 'Reinstall', '再インストール', 'Переустановить', '다시 설치', 'Reinstalar', 'Cài lại', 'إعادة التثبيت'],
  'openInstallerFailed': ['无法打开安装包：{path}', 'Cannot open installer: {path}', 'インストーラーを開けません：{path}', 'Не удалось открыть установщик: {path}', '설치 프로그램을 열 수 없습니다: {path}', 'No se puede abrir el instalador: {path}', 'Không thể mở trình cài đặt: {path}', 'تعذر فتح المُثبّت: {path}'],
  'openInstallerManual': ['请手动打开：{path}', 'Please open manually: {path}', '手動で開いてください：{path}', 'Откройте вручную: {path}', '수동으로 열어 주세요: {path}', 'Ábrelo manualmente: {path}', 'Vui lòng mở thủ công: {path}', 'يرجى الفتح يدويًا: {path}'],
  'forceUpdateTitle': ['强制更新', 'Mandatory update', '強制アップデート', 'Обязательное обновление', '강제 업데이트', 'Actualización obligatoria', 'Cập nhật bắt buộc', 'تحديث إلزامي'],
  'autoDownloadUpdateDesc': ['发现新版本时自动下载安装包', 'Download the installer automatically when a newer version is available', '新しいバージョンがある場合に自動でインストーラーをダウンロード', 'Автоматически загружать установщик при появлении новой версии', '새 버전이 있으면 설치 파일을 자동으로 다운로드', 'Descargar el instalador automáticamente cuando haya una versión nueva', 'Tự động tải trình cài đặt khi có phiên bản mới', 'تنزيل حزمة التثبيت تلقائيًا عند توفر إصدار أحدث'],
  'currentVersion': ['当前版本', 'Current version', '現在のバージョン', 'Текущая версия', '현재 버전', 'Versión actual', 'Phiên bản hiện tại', 'الإصدار الحالي'],
  'tunnel': ['隧道', 'Tunnel', 'トンネル', 'Туннель', '터널', 'Túnel', 'Đường hầm', 'نفق'],

  // 主题选择页：按主题文件里的中文 label / description 原文映射本地化
  'themePickerHint': ['选择界面视觉风格，切换后立即生效', 'Choose the interface visual style, applied immediately', 'インターフェースのビジュアルスタイルを選択（切り替えは即時反映）', 'Выберите визуальный стиль интерфейса — применяется сразу', '인터페이스 시각 스타일을 선택하세요. 전환 즉시 적용됩니다', 'Elige el estilo visual de la interfaz, se aplica al instante', 'Chọn phong cách giao diện, áp dụng ngay lập tức', 'اختر النمط البصري للواجهة، يُطبَّق فورًا'],
  'locateCurrentTheme': ['定位到当前主题', 'Jump to current theme', '現在のテーマへ移動', 'Перейти к текущей теме', '현재 테마로 이동', 'Ir al tema actual', 'Chuyển đến chủ đề hiện tại', 'الانتقال إلى النمط الحالي'],
  '瑞士极简': ['瑞士极简', 'Swiss Minimal', 'スイスミニマル', 'Швейцарский минимализм', '스위스 미니멀', 'Minimalismo suizo', 'Tối giản Thụy Sĩ', 'البساطة السويسرية'],
  '留白网格 · 柔和玻璃 · 低饱和青绿': ['留白网格 · 柔和玻璃 · 低饱和青绿', 'Grid whitespace · Soft glass · Muted teal', '余白グリッド・柔らかなガラス・低彩度ティール', 'Сетка с воздухом · Мягкое стекло · Приглушённый бирюзовый', '여백 그리드 · 부드러운 유리 · 저채도 청록', 'Cuadrícula con aire · Cristal suave · Verde azulado apagado', 'Lưới khoảng trắng · Kính mềm · Xanh ngọc dịu', 'شبكة بمساحات فارغة · زجاج ناعم · أخضر مزرق هادئ'],
  '新拟物': ['新拟物', 'Neumorphism', 'ニューモーフィズム', 'Неоморфизм', '뉴모피즘', 'Neumorfismo', 'Neumorphism', 'التصميم الناعم'],
  '柔光凸起 · 内外阴影 · 多彩粉彩': ['柔光凸起 · 内外阴影 · 多彩粉彩', 'Soft-raised panels · Inner and outer shadows · Multicolor pastels', '柔らかな浮き彫り・内外シャドウ・多色パステル', 'Мягкие выпуклые панели · Внутренние и внешние тени · Многоцветная пастель', '부드러운 돌출 패널 · 내외부 그림자 · 다채로운 파스텔', 'Paneles en relieve suave · Sombras internas y externas · Pasteles multicolor', 'Khối nổi mềm · Đổ bóng trong ngoài · Pastel đa sắc', 'ألواح بارزة ناعمة · ظلال داخلية وخارجية · باستيل متعدد الألوان'],
  '水墨宣纸': ['水墨宣纸', 'Ink Wash Paper', '水墨画用紙', 'Тушь и рисовая бумага', '수묵화 한지', 'Papel de tinta aguada', 'Giấy mực thủy mặc', 'ورق الحبر المغسول'],
  '宣纸肌理 · 远山墨晕 · 朱砂点睛': ['宣纸肌理 · 远山墨晕 · 朱砂点睛', 'Rice-paper fibers · Ink-washed mountains · Vermilion accents', '画仙紙の繊維・遠山の墨暈・朱砂の彩り', 'Волокна рисовой бумаги · Тушь размытых гор · Киноварные акценты', '화선지 섬유 · 수묵 원산 · 주사 포인트', 'Fibras de papel de arroz · Montañas a la tinta · Acentos bermellón', 'Thớ giấy dó · Núi mực loang · Điểm nhấn chu sa', 'ألياف ورق الأرز · جبال الحبر الممزوج · لمسات قرمزية'],
  '孔版印刷': ['孔版印刷', 'Risograph', '孔版印刷', 'Рисограф', '리소그래프', 'Risografía', 'In riso', 'طباعة الريسو'],
  '孔版叠色 · 半调网点 · 错版重影': ['孔版叠色 · 半调网点 · 错版重影', 'Spot-ink overprint · Halftone dots · Misregistered ghosting', 'スポットインクの重ね刷り・ハーフトーン網点・版ずれの重影', 'Наложение плашечных красок · Растровые точки · Смещение приводки', '별색 겹침 인쇄 · 하프톤 도트 · 어긋난 겹침', 'Sobreimpresión de tintas · Puntos de semitono · Desregistro fantasma', 'In chồng màu · Chấm halftone · Lệch bản in', 'تراكب أحبار خاصة · نقاط نصفية · انزياح الطباعة'],
  '纸雕花园': ['纸雕花园', 'Paper-cut Garden', 'ペーパーカットガーデン', 'Сад бумажной вырезки', '종이 조각 정원', 'Jardín de papel recortado', 'Vườn cắt giấy', 'حديقة الورق المقصوص'],
  '层叠剪纸 · 柔和投影 · 花草剪影': ['层叠剪纸 · 柔和投影 · 花草剪影', 'Layered paper cuts · Soft drop shadows · Botanical silhouettes', '重ね切り絵・柔らかな影・草花のシルエット', 'Слои бумажной вырезки · Мягкие тени · Растительные силуэты', '층층이 자른 종이 · 부드러운 그림자 · 초화 실루엣', 'Recortes de papel en capas · Sombras suaves · Siluetas botánicas', 'Cắt giấy nhiều lớp · Đổ bóng mềm · Bóng hoa cỏ', 'قصاصات ورقية متعددة الطبقات · ظلال ناعمة · ظلال نباتية'],
  '赛博霓虹': ['赛博霓虹', 'Cyber Neon', 'サイバーネオン', 'Кибер-неон', '사이버 네온', 'Neón ciberpunk', 'Neon giả tưởng', 'نيون سايبر'],
  '透视光网 · 荧光描边 · 等宽字形': ['透视光网 · 荧光描边 · 等宽字形', 'Perspective grid · Glowing edges · Monospace type', '遠近グリッド・蛍光ストローク・等幅フォント', 'Перспективная сетка · Светящиеся контуры · Моноширинный шрифт', '원근 그리드 · 형광 테두리 · 고정폭 글꼴', 'Rejilla en perspectiva · Bordes fluorescentes · Tipografía monoespaciada', 'Lưới phối cảnh · Viền huỳnh quang · Chữ đơn cách', 'شبكة منظورية · حواف متوهجة · خط أحادي العرض'],
  '孟菲斯波普': ['孟菲斯波普', 'Memphis Pop', 'メンフィス・ポップ', 'Мемфис-поп', '멤피스 팝', 'Pop Memphis', 'Pop Memphis', 'بوب ممفيس'],
  '撞色几何 · 粗黑描边 · 硬投影积木': ['撞色几何 · 粗黑描边 · 硬投影积木', 'Clashing shapes · Thick ink outlines · Hard-shadow blocks', '対比色の図形・太い黒枠・ハードシャドウ', 'Контрастные фигуры · Толстая обводка · Жёсткие тени', '대비 색상 도형 · 굵은 검은 테두리 · 하드 섀도 블록', 'Formas de colores · Contorno negro grueso · Bloques con sombra dura', 'Hình học tương phản · Viền đen đậm · Khối đổ bóng cứng', 'أشكال متباينة · حدود سوداء سميكة · ظلال صلبة'],
  '极光冰川': ['极光冰川', 'Aurora Glacier', 'オーロラ氷河', 'Ледник северного сияния', '오로라 빙하', 'Glaciar aurora', 'Sông băng cực quang', 'نهر جليدي شفقي'],
  '极光流带 · 冰晶折射 · 霜面玻璃': ['极光流带 · 冰晶折射 · 霜面玻璃', 'Flowing aurora · Ice crystal facets · Frosted glass', 'オーロラの帯・氷晶の屈折・霜ガラス', 'Потоки сияния · Грани льда · Морозное стекло', '흐르는 오로라 · 얼음 결정 굴절 · 서리 유리', 'Aurora fluyente · Facetas de hielo · Cristal escarchado', 'Dải cực quang · Tinh thể băng · Kính phủ sương', 'شرائط الشفق · انكسار بلوري · زجاج مصنفر'],
  '像素街机': ['像素街机', 'Pixel Arcade', 'ピクセルアーケード', 'Пиксельная аркада', '픽셀 아케이드', 'Arcade píxel', 'Arcade pixel', 'أركيد البكسل'],
  '像素晶格 · CRT 荧光 · 8-Bit 方块': ['像素晶格 · CRT 荧光 · 8-Bit 方块', 'Pixel lattice · CRT glow · 8-Bit blocks', 'ピクセル格子・CRT 蛍光・8 ビットブロック', 'Пиксельная решётка · Свечение CRT · 8-битные блоки', '픽셀 격자 · CRT 형광 · 8비트 블록', 'Retícula de píxeles · Resplandor CRT · Bloques 8-Bit', 'Lưới pixel · Huỳnh quang CRT · Khối 8-Bit', 'شبكة بكسل · توهج CRT · مكعبات 8-بت'],
  '蒸汽齿轮': ['蒸汽齿轮', 'Steam Gears', '蒸気歯車', 'Паровые шестерни', '증기 기어', 'Engranajes de vapor', 'Bánh răng hơi nước', 'تروس بخارية'],
  '黄铜齿轮 · 铆钉铜框 · 怀表刻度': ['黄铜齿轮 · 铆钉铜框 · 怀表刻度', 'Brass gears · Riveted copper frames · Pocket-watch dial', '黄銅の歯車・リベット銅枠・懐中時計の目盛り', 'Латунные шестерни · Клёпаные медные рамы · Циферблат', '황동 기어 · 리벳 구리 프레임 · 회중시계 눈금', 'Engranajes de latón · Marcos de cobre remachados · Esfera de reloj', 'Bánh răng đồng · Khung đồng tán đinh · Mặt đồng hồ quả quýt', 'تروس نحاسية · إطارات نحاسية مبرشمة · قرص ساعة جيب'],
  '糖果泡泡': ['糖果泡泡', 'Candy Bubbles', 'キャンディバブル', 'Конфетные пузыри', '캔디 버블', 'Burbujas de caramelo', 'Bong bóng kẹo', 'فقاعات الحلوى'],
  '气泡虹光 · 粉彩渐变 · 棉花糖描边': ['气泡虹光 · 粉彩渐变 · 棉花糖描边', 'Iridescent bubbles · Pastel gradients · Marshmallow outlines', '虹色バブル・パステルグラデーション・マシュマロ縁取り', 'Радужные пузыри · Пастельные градиенты · Зефирные контуры', '무지개빛 버블 · 파스텔 그라데이션 · 마시멜로 테두리', 'Burbujas iridiscentes · Degradados pastel · Contornos malvavisco', 'Bong bóng óng ánh · Chuyển sắc pastel · Viền kẹo dẻo', 'فقاعات قزحية · تدرجات باستيل · حدود مارشميلو'],
  'tunModeHint': ['TUN 隧道模式（关闭则使用系统代理）', 'TUN tunnel mode (off = system proxy)', 'TUN トンネルモード（オフ時はシステムプロキシ）', 'Режим TUN (выкл. — системный прокси)', 'TUN 터널 모드 (끄면 시스템 프록시)', 'Modo túnel TUN (desactivado = proxy del sistema)', 'Chế độ TUN (tắt = proxy hệ thống)', 'وضع نفق TUN (عند الإيقاف = وكيل النظام)'],
  'tunStartFailed': ['TUN 启动失败，已切回系统代理', 'TUN failed to start, switched back to system proxy', 'TUN の起動に失敗したため、システムプロキシに戻しました', 'Не удалось запустить TUN, возвращён системный прокси', 'TUN 시작에 실패하여 시스템 프록시로 되돌렸습니다', 'Error al iniciar TUN, se volvió al proxy del sistema', 'Không thể khởi động TUN, đã chuyển lại proxy hệ thống', 'فشل تشغيل TUN، تم الرجوع إلى وكيل النظام'],
};

extension AppLocalizationsExtra on AppLocalizations {
  String _tr(String key) {
    final values = _extra[key];
    if (values == null) return key;
    final locale = Intl.defaultLocale ?? '';
    if (locale.startsWith('en')) return values[1];
    if (locale.startsWith('ja')) return values[2];
    if (locale.startsWith('ru')) return values[3];
    if (locale.startsWith('ko')) return values[4];
    if (locale.startsWith('es')) return values[5];
    if (locale.startsWith('vi')) return values[6];
    if (locale.startsWith('ar')) return values[7];
    return values[0];
  }

  /// 服务端更新日志目前是固定中文，按原文映射到本地多语言。
  /// 未收录的条目保持原文，避免误译。
  String localizeChangelog(String text) {
    switch (text.trim()) {
      case '视觉与交互体验优化':
        return _tr('changelogVisual');
      case '修复已知问题':
        return _tr('changelogFixes');
      default:
        return text;
    }
  }

  /// 设备信息字段标签按中文 key 查表
  String trLabel(String label) => _tr(label);

  /// 语言选择项显示名
  String localeName(String value) {
    final full = _tr(value);
    if (full != value) return full;
    return _tr(value.split('_').first);
  }

  String get needLogin => _tr('needLogin');
  String get goLogin => _tr('goLogin');
  String get secureNetwork => _tr('secureNetwork');
  String get notConnected => _tr('notConnected');
  String get proxiesBrand => _tr('proxiesBrand');
  String get accountBrand => _tr('accountBrand');
  String get refreshUserInfo => _tr('refreshUserInfo');
  String get clearCache => _tr('clearCache');
  String get currentCache => _tr('currentCache');
  String get clearCacheDesc => _tr('clearCacheDesc');
  String get confirmClear => _tr('confirmClear');
  String get cacheCleared => _tr('cacheCleared');
  String get uploadTraffic => _tr('uploadTraffic');
  String get downloadTraffic => _tr('downloadTraffic');
  String get totalTraffic => _tr('totalTraffic');
  String get lastLoginTime => _tr('lastLoginTime');
  String get lastCheckInTime => _tr('lastCheckInTime');
  String get login => _tr('login');
  String get logout => _tr('logout');
  String get confirmLogoutTitle => _tr('confirmLogoutTitle');
  String get confirmLogoutBody => _tr('confirmLogoutBody');
  String get logoutButton => _tr('logoutButton');
  String get notLoggedIn => _tr('notLoggedIn');
  String get userNotLoggedIn => _tr('userNotLoggedIn');
  String get renewFailed => _tr('renewFailed');
  String get networkError => _tr('networkError');
  String get recharge => _tr('recharge');
  String get confirmRenew => _tr('confirmRenew');
  String get activate => _tr('activate');
  String get annual => _tr('annual');
  String get monthly => _tr('monthly');
  String get renewSuccess => _tr('renewSuccess');
  String get activateSuccess => _tr('activateSuccess');
  String get normal => _tr('normal');
  String get checkIn => _tr('checkIn');
  String get checkingIn => _tr('checkingIn');
  String get checkedIn => _tr('checkedIn');
  String get checkInLaterFailed => _tr('checkInLaterFailed');
  String get checkInSuccess => _tr('checkInSuccess');
  String get checkInNetworkFailed => _tr('checkInNetworkFailed');
  String get free => _tr('free');
  String get messageNotice => _tr('messageNotice');
  String get refreshMessages => _tr('refreshMessages');
  String get markAllRead => _tr('markAllRead');
  String get markReadFailed => _tr('markReadFailed');
  String get noMessages => _tr('noMessages');
  String get loadFailed => _tr('loadFailed');
  String get traffic => _tr('traffic');
  String get freeDailyTraffic => _tr('freeDailyTraffic');
  String get vipTraffic => _tr('vipTraffic');
  String get freeTrafficResetHint => _tr('freeTrafficResetHint');
  String get freeTrafficLimitReached => _tr('freeTrafficLimitReached');
  String get freeTrafficSwitchedToVip => _tr('freeTrafficSwitchedToVip');
  String get trafficResetTime => _tr('trafficResetTime');
  String get renew => _tr('renew');
  String get vipMember => _tr('vipMember');
  String get autoRenew => _tr('autoRenew');
  String get autoRenewEnabled => _tr('autoRenewEnabled');
  String get autoRenewDisabled => _tr('autoRenewDisabled');
  String get normalUser => _tr('normalUser');
  String get balanceText => _tr('balance');
  String get vipRemaining => _tr('vipRemaining');
  String get vipLabel => _tr('vip');
  String get deviceInfo => _tr('deviceInfo');
  String get deviceInfoFailed => _tr('deviceInfoFailed');
  String get connectedDevices => _tr('connectedDevices');
  String get noConnectedDevices => _tr('noConnectedDevices');
  String get unknownDevice => _tr('unknownDevice');
  String get lastReported => _tr('lastReported');
  String deviceLimitReached(int max) =>
      _tr('deviceLimitReached').replaceAll('%d', '$max');
  String get annualPlan => _tr('annual');
  String get monthlyPlan => _tr('monthly');

  String get usernameLabel => _tr('usernameLabel');
  String get passwordLabel => _tr('passwordLabel');
  String get exit => _tr('exit');
  String get loginEmptyFields => _tr('loginEmptyFields');
  String get loginMissingToken => _tr('loginMissingToken');
  String get customerSupport => _tr('customerSupport');
  String get supportTitle => _tr('supportTitle');
  String get supportWelcome => _tr('supportWelcome');
  String get supportInputHint => _tr('supportInputHint');
  String get loginTokenParseFailed => _tr('loginTokenParseFailed');
  String get loginFailed => _tr('loginFailed');
  String get loginError => _tr('loginError');
  String get vipNodes => _tr('vipNodes');
  String get freeNodes => _tr('freeNodes');
  String get vipRequiredTip => _tr('vipRequiredTip');
  String get goSubscribe => _tr('goSubscribe');
  String get trafficPack => _tr('trafficPack');
  String get days => _tr('days');
  String get buyTrafficSuccess => _tr('buyTrafficSuccess');
  String get buyFailed => _tr('buyFailed');

  String buyTrafficConfirmText(String name, String price) =>
      _tr('buyTrafficConfirm')
          .replaceAll('{name}', name)
          .replaceAll('{price}', price);

  String get trafficPackExpiryNote => _tr('trafficPackExpiryNote');

  String packRemainingText(String value) =>
      _tr('packRemaining').replaceAll('{v}', value);

  String packExpiresOnText(String date) =>
      _tr('packExpiresOn').replaceAll('{date}', date);

  String renewConfirmText({required bool isVip, required bool annual}) {
    return _tr('renewConfirm')
        .replaceAll('{action}', isVip ? activate : renew)
        .replaceAll('{plan}', annual ? annualPlan : monthlyPlan);
  }

  String get downloadingUpdate => _tr('downloadingUpdate');

  String get restartUpdate => _tr('restartUpdate');

  String get dmgAppNotFound => _tr('dmgAppNotFound');

  String get downloadComplete => _tr('downloadComplete');

  String downloadFailed(Object error) =>
      _tr('downloadFailed').replaceAll('{error}', '$error');

  String get laterShort => _tr('laterShort');

  String get reinstall => _tr('reinstall');

  String openInstallerFailed(String path) =>
      _tr('openInstallerFailed').replaceAll('{path}', path);

  String openInstallerManual(String path) =>
      _tr('openInstallerManual').replaceAll('{path}', path);

  String get forceUpdateTitle => _tr('forceUpdateTitle');

  String get autoDownloadUpdateDesc => _tr('autoDownloadUpdateDesc');

  String get currentVersion => _tr('currentVersion');

  String get tunnel => _tr('tunnel');

  String get tunModeHint => _tr('tunModeHint');

  String get tunStartFailed => _tr('tunStartFailed');

  /// 主题选择页文案：未收录的主题原文直接回落。
  String get themePickerHint => _tr('themePickerHint');

  String get locateCurrentTheme => _tr('locateCurrentTheme');

  String themeLabel(String label) => _tr(label);

  String themeDescription(String description) => _tr(description);
}
