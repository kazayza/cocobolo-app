import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// بناء كتاب EPUB لورقة الجوب أوردر بلا حزم خارجية: ملف ZIP
/// بلا ضغط (stored) وmimetype أولًا كما تشترط المواصفة.
/// الورقة والكتاب بلا أسعار ولا تكاليف دائمًا.

class EpubImage {
  final String id;
  final String fileName;
  final String mediaType;
  final Uint8List bytes;
  const EpubImage(this.id, this.fileName, this.mediaType, this.bytes);
}

String _esc(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// جدول CRC32 القياسي لملفات ZIP.
final List<int> _crcTable = () {
  final table = List<int>.filled(256, 0);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

int _crc32(Uint8List data) {
  var crc = 0xFFFFFFFF;
  for (final byte in data) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// ZIP بلا ضغط: ترويسات محلية + دليل مركزي + نهاية الدليل.
Uint8List buildStoredZip(List<(String, Uint8List)> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  for (final (name, data) in files) {
    final nameBytes = utf8.encode(name);
    final crc = _crc32(data);
    final offset = out.length;
    final local = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 0x0800, Endian.little) // UTF-8 names
      ..setUint16(8, 0, Endian.little) // stored
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0x21, Endian.little) // 1980-01-01
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, data.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, nameBytes.length, Endian.little)
      ..setUint16(28, 0, Endian.little);
    out.add(local.buffer.asUint8List());
    out.add(nameBytes);
    out.add(data);

    final entry = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x0800, Endian.little)
      ..setUint16(10, 0, Endian.little)
      ..setUint16(12, 0, Endian.little)
      ..setUint16(14, 0x21, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, data.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, nameBytes.length, Endian.little)
      ..setUint32(42, offset, Endian.little);
    central.add(entry.buffer.asUint8List());
    central.add(nameBytes);
  }
  final centralBytes = central.toBytes();
  final centralOffset = out.length;
  out.add(centralBytes);
  final end = ByteData(22)
    ..setUint32(0, 0x06054b50, Endian.little)
    ..setUint16(8, files.length, Endian.little)
    ..setUint16(10, files.length, Endian.little)
    ..setUint32(12, centralBytes.length, Endian.little)
    ..setUint32(16, centralOffset, Endian.little);
  out.add(end.buffer.asUint8List());
  return out.toBytes();
}

String _page(String title, String body) =>
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<html xmlns="http://www.w3.org/1999/xhtml" lang="ar" dir="rtl">'
    '<head><title>${_esc(title)}</title>'
    '<style>body{font-family:sans-serif;line-height:1.8;margin:24px}'
    'h1{font-size:22px}h2{font-size:18px}img{max-width:100%}'
    '.muted{color:#555}</style></head><body>$body</body></html>';

/// [sections] عنوان ونص كل قسم، و[images] صور مضمّنة بأسماء
/// ملفاتها؛ صورة القسم تُذكر بعلامة {{img:id}} داخل نصه.
Uint8List buildSheetEpub({
  required String title,
  required String identifier,
  required List<(String, String)> sections,
  List<EpubImage> images = const [],
}) {
  final files = <(String, Uint8List)>[
    ('mimetype', Uint8List.fromList(utf8.encode('application/epub+zip'))),
    (
      'META-INF/container.xml',
      Uint8List.fromList(utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<container version="1.0" '
          'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
          '<rootfiles><rootfile full-path="OEBPS/content.opf" '
          'media-type="application/oebps-package+xml"/></rootfiles>'
          '</container>')),
    ),
  ];

  final manifest = StringBuffer()
    ..writeln('<item id="nav" href="nav.xhtml" '
        'media-type="application/xhtml+xml" properties="nav"/>');
  final spine = StringBuffer();
  final navItems = StringBuffer();
  for (var i = 0; i < sections.length; i++) {
    manifest.writeln('<item id="s$i" href="s$i.xhtml" '
        'media-type="application/xhtml+xml"/>');
    spine.writeln('<itemref idref="s$i"/>');
    navItems.writeln(
        '<li><a href="s$i.xhtml">${_esc(sections[i].$1)}</a></li>');
  }
  for (final image in images) {
    manifest.writeln('<item id="${_esc(image.id)}" '
        'href="images/${_esc(image.fileName)}" '
        'media-type="${_esc(image.mediaType)}"/>');
  }

  files.add((
    'OEBPS/content.opf',
    Uint8List.fromList(utf8.encode(
        '<?xml version="1.0" encoding="utf-8"?>'
        '<package xmlns="http://www.idpf.org/2007/opf" '
        'unique-identifier="bookid" version="3.0">'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
        '<dc:identifier id="bookid">${_esc(identifier)}</dc:identifier>'
        '<dc:title>${_esc(title)}</dc:title>'
        '<dc:language>ar</dc:language>'
        '<meta property="dcterms:modified">'
        '2026-01-01T00:00:00Z</meta></metadata>'
        '<manifest>$manifest</manifest>'
        '<spine>$spine</spine></package>')),
  ));
  files.add((
    'OEBPS/nav.xhtml',
    Uint8List.fromList(utf8.encode(_page(
      'الفهرس',
      '<h1>${_esc(title)}</h1><nav epub:type="toc" '
          'xmlns:epub="http://www.idpf.org/2007/ops">'
          '<ol>$navItems</ol></nav>',
    ))),
  ));
  for (var i = 0; i < sections.length; i++) {
    var body = sections[i].$2;
    for (final image in images) {
      body = body.replaceAll(
        '{{img:${image.id}}}',
        '<p><img src="images/${_esc(image.fileName)}" '
        'alt="${_esc(sections[i].$1)}"/></p>',
      );
    }
    body = body.replaceAll(RegExp(r'\{\{img:[^}]+\}\}'), '');
    files.add((
      'OEBPS/s$i.xhtml',
      Uint8List.fromList(utf8.encode(_page(sections[i].$1, body))),
    ));
  }
  for (final image in images) {
    files.add(('OEBPS/images/${image.fileName}', image.bytes));
  }
  return buildStoredZip(files);
}

/// حفظ الكتاب في مجلد وإرجاع مساره الكامل.
Future<String> saveSheetEpub(
  String directoryPath,
  String fileName,
  Uint8List bytes,
) async {
  final file = File('$directoryPath/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
