import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<String?> storageCapacity() async {
  try {
    final estimate = await web.window.navigator.storage.estimate().toDart;
    final retained =
        (await web.window.navigator.storage.persisted().toDart).toDart;
    final used = estimate.usage / (1024 * 1024);
    final quota = estimate.quota / (1024 * 1024 * 1024);
    return '已用 ${used.toStringAsFixed(1)} MB / 浏览器配额 ${quota.toStringAsFixed(1)} GB\n${retained ? '已启用持久化保护' : '浏览器自动管理空间'}';
  } catch (_) {
    return '此浏览器不提供存储容量估算';
  }
}

Future<bool> retainStorage() async {
  try {
    return (await web.window.navigator.storage.persist().toDart).toDart;
  } catch (_) {
    return false;
  }
}
