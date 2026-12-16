// اختبارات منطق العلامة المائية للمستطلع — نقية بلا شبكة ولا إضافات.
import 'package:flutter_test/flutter_test.dart';
import 'package:cocobolo_app/services/notification_watermark.dart';

void main() {
  group('NotificationWatermark', () {
    test('البذر الأول صامت: يرفع العلامة ولا يُبلغ عن جديد', () {
      final w = NotificationWatermark();
      final notified = w.processPoll([3, 9, 5]);
      expect(notified, isFalse);
      expect(w.lastId, 9);
      expect(w.seeded, isTrue);
    });

    test('بعد البذر: نفس المعرّفات لا تُبلغ، ومعرّف أعلى يُبلغ مرة واحدة', () {
      final w = NotificationWatermark();
      w.processPoll([10, 20]);
      expect(w.processPoll([10, 20]), isFalse);
      expect(w.processPoll([20, 25]), isTrue);
      expect(w.lastId, 25);
      // لا تكرار لنفس الوصول في الفحص التالي
      expect(w.processPoll([25]), isFalse);
    });

    test('قائمة فارغة عند البذر: تبقى العلامة صفرًا وتصبح مبذورة', () {
      final w = NotificationWatermark();
      expect(w.processPoll(const []), isFalse);
      expect(w.lastId, 0);
      expect(w.seeded, isTrue);
      expect(w.processPoll([1]), isTrue);
    });

    test('observe يرفع العلامة دون بذر ودون إبلاغ (مسار دفعات المقدمة)', () {
      final w = NotificationWatermark();
      w.observe([7]);
      expect(w.lastId, 7);
      expect(w.seeded, isFalse);
      // البذر اللاحق من الخادم يبقى صامتًا حتى فوق معرّف الدفعة
      expect(w.processPoll([7, 8]), isFalse);
      expect(w.lastId, 8);
    });

    test('unseed يجعل الفحص التالي بذرًا صامتًا مع إبقاء العلامة', () {
      final w = NotificationWatermark();
      w.processPoll([10]);
      w.unseed();
      expect(w.seeded, isFalse);
      expect(w.lastId, 10);
      expect(w.processPoll([10, 30]), isFalse);
      expect(w.lastId, 30);
    });

    test('newIdsFromPoll: البذر صامت، ثم يعيد الجديد فقط بترتيب الورود', () {
      final w = NotificationWatermark();
      expect(w.newIdsFromPoll([3, 9, 5]), isEmpty);
      expect(w.newIdsFromPoll([9, 12]), [12]);
      expect(w.newIdsFromPoll([12]), isEmpty);
    });

    test('newIdsFromPoll: قائمة تنازلية لا تُسقط الأصغر الجديد', () {
      final w = NotificationWatermark();
      w.newIdsFromPoll([10]);
      // الخادم قد يرسل غير المقروء تنازليًا: 25 و20 كلاهما جديد فوق 10
      expect(w.newIdsFromPoll([25, 20]), [25, 20]);
      expect(w.lastId, 25);
    });

    test('reset يصفّر كل شيء (تغيّر المستخدم)', () {
      final w = NotificationWatermark();
      w.processPoll([50]);
      w.reset();
      expect(w.lastId, 0);
      expect(w.seeded, isFalse);
      // بعد التصفير يعود السلوك لبذر صامت
      expect(w.processPoll([50]), isFalse);
    });
  });
}
