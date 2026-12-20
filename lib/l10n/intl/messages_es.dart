// 西班牙语：常用词条覆盖，其余回退到英文消息表
import 'package:intl/message_lookup_by_library.dart';

import 'messages_en.dart' as en;

final messages = MessageLookup();

class MessageLookup extends MessageLookupByLibrary {
  String get localeName => 'es';

  static String nullTip(label) => 'Aún no hay $label';

  @override
  Map<String, Function> get messages => {
    ...en.messages.messages,
    'about': MessageLookupByLibrary.simpleMessage('Acerca de'),
    'cancel': MessageLookupByLibrary.simpleMessage('Cancelar'),
    'confirm': MessageLookupByLibrary.simpleMessage('Confirmar'),
    'connected': MessageLookupByLibrary.simpleMessage('Conectado'),
    'connecting': MessageLookupByLibrary.simpleMessage('Conectando...'),
    'connections': MessageLookupByLibrary.simpleMessage('Conexiones'),
    'dashboard': MessageLookupByLibrary.simpleMessage('Panel'),
    'days': MessageLookupByLibrary.simpleMessage('Días'),
    'defaultText': MessageLookupByLibrary.simpleMessage('Predeterminado'),
    'desc': MessageLookupByLibrary.simpleMessage(
      'Equipo en el extranjero, una marca con diez años de trayectoria y total confianza. Nodos de alta velocidad en varios países, realmente lo mereces.',
    ),
    'delayTest': MessageLookupByLibrary.simpleMessage('Prueba de velocidad'),
    'vipExpiredAutoDisconnect': MessageLookupByLibrary.simpleMessage('VIP expired, connection closed automatically'),
    'trafficLimitAutoDisconnect': MessageLookupByLibrary.simpleMessage('Traffic limit reached, connection closed automatically'),
    'direct': MessageLookupByLibrary.simpleMessage('Directo'),
    'global': MessageLookupByLibrary.simpleMessage('Global'),
    'home': MessageLookupByLibrary.simpleMessage('Inicio'),
    'infiniteTime': MessageLookupByLibrary.simpleMessage('Vigencia indefinida'),
    'language': MessageLookupByLibrary.simpleMessage('Idioma'),
    'logs': MessageLookupByLibrary.simpleMessage('Registros'),
    'mine': MessageLookupByLibrary.simpleMessage('Mío'),
    'none': MessageLookupByLibrary.simpleMessage('Ninguno'),
    'nullTip': nullTip,
    'profiles': MessageLookupByLibrary.simpleMessage('Perfiles'),
    'proxies': MessageLookupByLibrary.simpleMessage('Proxies'),
    'proxyGroup': MessageLookupByLibrary.simpleMessage('Grupo proxy'),
    'requests': MessageLookupByLibrary.simpleMessage('Solicitudes'),
    'resources': MessageLookupByLibrary.simpleMessage('Recursos'),
    'rule': MessageLookupByLibrary.simpleMessage('Regla'),
    'search': MessageLookupByLibrary.simpleMessage('Buscar'),
    'theme': MessageLookupByLibrary.simpleMessage('Tema'),
    'tip': MessageLookupByLibrary.simpleMessage('Consejo'),
    'tools': MessageLookupByLibrary.simpleMessage('Herramientas'),
    'en': MessageLookupByLibrary.simpleMessage('Inglés'),
    'ja': MessageLookupByLibrary.simpleMessage('Japonés'),
    'ru': MessageLookupByLibrary.simpleMessage('Ruso'),
    'zh_CN': MessageLookupByLibrary.simpleMessage('Chino simplificado'),
  };
}
