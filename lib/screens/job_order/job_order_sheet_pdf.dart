import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../services/job_order_module_service.dart';
import '../manufacturing/manufacturing_common.dart';

/// PDF ورقة أمر التشغيل — مرآة الويب: غلاف/فهرس أولًا، ثم كل
/// منتج بصفحاته كاملة (مواصفات وتفاصيل ورسم 2D وتصميم مصنع)،
/// وصفحة اعتماد أخيرة بنصها الحرفي. بلا أسعار ولا تكاليف.
/// الخط Tajawal من Google Fonts، وعند تعذر جلبه أصول Cairo
/// القائمة في التطبيق حتى لا يتعطل التصدير.
class JobOrderSheetPdf {
  final Map<String, dynamic> data;

  const JobOrderSheetPdf(this.data);

  Map<String, dynamic> get _invoice => mMap(data['invoice']);
  Map<String, dynamic> get _customer => mMap(data['customer']);
  Map<String, dynamic> get _people => mMap(data['people']);
  List<Map<String, dynamic>> get _products => mList(data['products']);
  bool get _isSelection => mBool(data['isSelection']);

  static final PdfColor _navy = PdfColor.fromHex('#102139');
  static final PdfColor _gold = PdfColor.fromHex('#C8A95E');
  static final PdfColor _cream = PdfColor.fromHex('#F7F1E5');
  static final PdfColor _inner = PdfColor.fromHex('#F2EBDD');
  static final PdfColor _border = PdfColor.fromHex('#E6E0D2');
  static final PdfColor _ink = PdfColor.fromHex('#102139');
  static final PdfColor _muted = PdfColor.fromHex('#5B6577');

  String get _fileName => _isSelection &&
          mStr(_invoice['invoiceNumber']).isEmpty
      ? 'job-order-selected-products.pdf'
      : 'job-order-${mStr(_invoice['invoiceNumber'], 'sheet')}.pdf';

  Future<void> printPdf() async {
    final bytes = await build();
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: _fileName,
    );
  }

  Future<void> sharePdf() async {
    final bytes = await build();
    await Printing.sharePdf(bytes: bytes, filename: _fileName);
  }

  Future<Uint8List> build() async {
    pw.Font base;
    pw.Font bold;
    try {
      base = await PdfGoogleFonts.tajawalRegular();
      bold = await PdfGoogleFonts.tajawalBold();
    } catch (_) {
      base = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
      );
      bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Cairo-Bold.ttf'),
      );
    }
    final images = await _fetchImages();
    final pdf = pw.Document();
    final theme = pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: base, bold: bold),
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.fromLTRB(28, 64, 28, 44),
      buildBackground: (context) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Container(color: _cream),
      ),
    );

    pdf.addPage(_page(theme, _cover(images)));
    for (final product in _products) {
      pdf.addPage(_page(theme, _productSpec(product, images)));
      pdf.addPage(_page(theme, _productDetails(product, images)));
      pdf.addPage(_page(theme, _pieceImages(
        product,
        title: 'رسم 2D',
        emptyText: 'لا يوجد رسم 2D مرفق لهذه القطعة',
        imagesOf: (piece) => ((piece['drawingImages'] as List?) ?? const [])
            .map((path) => path.toString())
            .toList(),
        images: images,
      )));
      pdf.addPage(_page(theme, _pieceImages(
        product,
        title: 'تصميم مصنع',
        emptyText: 'لا يوجد تصميم مصنع مرفق لهذه القطعة',
        imagesOf: (piece) => ((piece['manufacturingImages'] as List?) ??
                const [])
            .map((path) => path.toString())
            .toList(),
        images: images,
      )));
    }
    pdf.addPage(_page(theme, _approval()));
    return pdf.save();
  }

  pw.MultiPage _page(pw.PageTheme theme, List<pw.Widget> body) {
    return pw.MultiPage(
      pageTheme: theme,
      header: (context) => _header(),
      footer: (context) => _footer(context),
      build: (context) => body,
    );
  }

  pw.Widget _header() {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border(
          bottom: pw.BorderSide(color: _gold, width: 2),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'أمر تشغيل',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                [
                  mStr(_customer['name']),
                  mStr(_customer['address']),
                  if (_isSelection) 'منتجات مختارة',
                ].where((part) => part.trim().isNotEmpty).join(' · '),
                style: pw.TextStyle(color: _gold, fontSize: 9),
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                mStr(_invoice['invoiceNumber']).isEmpty
                    ? '${_products.length} منتج'
                    : mStr(_invoice['invoiceNumber']),
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                mStr(_invoice['deliveryDate']).isNotEmpty
                    ? 'التسليم ${mDate(_invoice['deliveryDate'])}'
                    : 'مدة التصنيع ${mInt(_invoice['manufacturingDays'])} يوم',
                style: pw.TextStyle(color: _gold, fontSize: 9),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _footer(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _gold, width: 1)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            mStr(_invoice['invoiceNumber']).isEmpty
                ? 'أمر تشغيل · منتجات مختارة'
                : 'أمر تشغيل · ${mStr(_invoice['invoiceNumber'])}',
            style: pw.TextStyle(color: _muted, fontSize: 9),
          ),
          pw.Text(
            [
              mStr(_customer['name']),
              mStr(_customer['address']),
            ].where((part) => part.trim().isNotEmpty).join(' · '),
            style: pw.TextStyle(color: _muted, fontSize: 9),
          ),
          pw.Text(
            'صفحة ${context.pageNumber} من ${context.pagesCount}',
            style: pw.TextStyle(color: _muted, fontSize: 9),
          ),
        ],
      ),
    );
  }

  pw.Widget _title(String text, {String? subtitle}) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Text(
          text,
          style: pw.TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (subtitle != null && subtitle.isNotEmpty)
          pw.Text(
            subtitle,
            style: pw.TextStyle(color: _muted, fontSize: 11),
          ),
        pw.Container(
          height: 2,
          margin: const pw.EdgeInsets.symmetric(vertical: 8),
          color: _gold,
        ),
      ],
    );
  }

  pw.Widget _card(List<pw.Widget> children) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _border),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  pw.Widget _line(String label, String value, {bool strong = false}) {
    if (value.trim().isEmpty) return pw.SizedBox();
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            flex: 2,
            child: pw.Text(
              label,
              style: pw.TextStyle(color: _muted, fontSize: 10.5),
            ),
          ),
          pw.Expanded(
            flex: 3,
            child: pw.Text(
              value,
              style: pw.TextStyle(
                color: _ink,
                fontSize: 11,
                fontWeight:
                    strong ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _image(pw.MemoryImage? image, String emptyText,
      {double height = 170}) {
    return pw.Container(
      height: height,
      decoration: pw.BoxDecoration(
        color: _inner,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _border),
      ),
      child: image == null
          ? pw.Center(
              child: pw.Text(
                emptyText,
                style: pw.TextStyle(color: _muted, fontSize: 11),
              ),
            )
          : pw.ClipRRect(
              horizontalRadius: 10,
              verticalRadius: 10,
              child: pw.Image(image, fit: pw.BoxFit.cover),
            ),
    );
  }

  List<pw.Widget> _cover(Map<String, pw.MemoryImage> images) {
    final widgets = <pw.Widget>[
      _title('فهرس أمر التشغيل',
          subtitle: [
            '${_products.length} منتج',
            mStr(_customer['name']),
            if (_isSelection) 'منتجات مختارة',
          ].where((part) => part.trim().isNotEmpty).join(' · ')),
      _card([
        if (_isSelection) _line('نوع الورقة', 'منتجات مختارة', strong: true),
        _line('رقم الفاتورة', mStr(_invoice['invoiceNumber']), strong: true),
        _line('العميل', mStr(_customer['name'])),
        _line(
            'تاريخ الاعتماد',
            mStr(_invoice['approvalDate']).isEmpty
                ? ''
                : mDate(_invoice['approvalDate'])),
        _line(
            'تاريخ التسليم',
            mStr(_invoice['deliveryDate']).isEmpty
                ? ''
                : mDate(_invoice['deliveryDate']),
            strong: true),
        _line('العنوان', mStr(_customer['address'])),
        _line('الهاتف', mStr(_customer['phone'])),
        _line('مدة التصنيع', '${mInt(_invoice['manufacturingDays'])} يوم'),
      ]),
    ];
    var page = 2;
    for (final product in _products) {
      final pieces = mList(product['pieces']);
      widgets.add(_card([
        pw.Text(
          '${mInt(product['index'])}. ${mStr(product['name'])}',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        _line('الكود', mStr(product['code'])),
        if (_isSelection) _line('العميل', mStr(product['customerName'])),
        if (_isSelection) _line('الهاتف', mStr(product['customerPhone'])),
        if (_isSelection)
          _line(
              'رقم الفاتورة',
              mStr(product['invoiceNumber']).isEmpty
                  ? 'بدون فاتورة'
                  : mStr(product['invoiceNumber'])),
        _line('الكمية', mStr(product['quantityText'])),
        _line('المكونات', mStr(product['componentsText'])),
        _line('الصفحات', '$page - ${page + 3}'),
        for (final piece in pieces)
          _line(
            mStr(piece['name']),
            [
              '× ${mStr(piece['quantityText'])}',
              mStr(piece['size']),
            ].where((s) => s.trim().isNotEmpty).join(' · '),
          ),
      ]));
      page += 4;
    }
    widgets.add(_card([
      pw.Text(
        'صفحات الورقة',
        style: pw.TextStyle(
          color: _ink,
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
      _line('الفهرس', 'صفحة 1'),
      for (final product in _products)
        _line(mStr(product['name']), 'مواصفات وتفاصيل ورسم 2D وتصميم مصنع'),
      _line('الاعتماد', 'الصفحة الأخيرة'),
    ]));
    widgets.add(_signatures());
    return widgets;
  }

  pw.Widget _signatures({bool approval = false}) {
    pw.Widget slot(String label, String name, {bool sign = true}) {
      return pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(color: _muted, fontSize: 10),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              name.isEmpty ? '—' : name,
              style: pw.TextStyle(
                color: _ink,
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (sign) ...[
              pw.SizedBox(height: 26),
              pw.Container(height: 1, color: _gold),
              pw.Text(
                'التوقيع',
                style: pw.TextStyle(color: _muted, fontSize: 9),
              ),
            ],
          ],
        ),
      );
    }

    return _card([
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (approval) ...[
            slot('العميل', mStr(_customer['name'])),
            pw.SizedBox(width: 12),
          ],
          slot('مهندس التصميم', mStr(_people['designName'])),
          pw.SizedBox(width: 12),
          // مهندس التنفيذ اسمه فقط، بلا خانة توقيع كما في الويب
          slot('مهندس التنفيذ', mStr(_people['executionName']), sign: false),
          pw.SizedBox(width: 12),
          slot('موظف المبيعات', mStr(_people['salesName'])),
        ],
      ),
    ]);
  }

  List<pw.Widget> _productSpec(
    Map<String, dynamic> product,
    Map<String, pw.MemoryImage> images,
  ) {
    final pieces = mList(product['pieces']);
    return [
      _title(
        '${mInt(product['index'])}. ${mStr(product['name'])}',
        subtitle: [
          mStr(product['code']),
          'الكمية ${mStr(product['quantityText'])}',
          if (_isSelection)
            mStr(product['invoiceNumber']).isEmpty
                ? 'بدون فاتورة'
                : mStr(product['invoiceNumber'])
          else
            mStr(_invoice['invoiceNumber']),
          if (!_isSelection && mStr(_invoice['deliveryDate']).isNotEmpty)
            'التسليم ${mDate(_invoice['deliveryDate'])}',
        ].where((part) => part.trim().isNotEmpty).join(' · '),
      ),
      _image(
        images['hero:${mInt(product['productId'])}'],
        'لا توجد صورة 3D معتمدة للمنتج',
        height: 220,
      ),
      pw.SizedBox(height: 6),
      pw.Text(
        JobOrderModuleService.approvedThreeDUrl(product['approvedThreeD'])
                .isNotEmpty
            ? 'صورة 3D معتمدة على هذا الجوب أوردر'
            : product['heroImageId'] != null
                ? 'اقتراح كتالوج — بانتظار اعتماد المهندس'
                : 'صورة 3D ناقصة',
        style: pw.TextStyle(color: _muted, fontSize: 11),
      ),
      pw.SizedBox(height: 10),
      _card([
        pw.Text(
          'المكونات',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        if (pieces.isEmpty)
          pw.Text(
            'بدون مكونات',
            style: pw.TextStyle(color: _muted, fontSize: 11),
          ),
        for (final piece in pieces) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          _line('المقاس', mStr(piece['size'])),
          _line('المتغيرات', mStr(piece['variables'])),
          _line('الاستبعادات', mStr(piece['exclusions'])),
        ],
      ]),
      if (mStr(product['manufacturingDescription']).isNotEmpty)
        _card([
          pw.Text(
            'ملاحظات التصنيع',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Text(
            mStr(product['manufacturingDescription']),
            style: pw.TextStyle(color: _ink, fontSize: 11, height: 1.6),
          ),
        ]),
    ];
  }

  List<pw.Widget> _productDetails(
    Map<String, dynamic> product,
    Map<String, pw.MemoryImage> images,
  ) {
    final widgets = <pw.Widget>[
      _title('تفاصيل ${mStr(product['name'])}'),
      _card([
        pw.Text(
          'بيانات المنتج',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          mStr(product['description'], 'لا يوجد وصف.'),
          style: pw.TextStyle(color: _ink, fontSize: 11, height: 1.6),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          mStr(product['manufacturingDescription'],
              'لا توجد ملاحظات تصنيع'),
          style: pw.TextStyle(color: _muted, fontSize: 11, height: 1.6),
        ),
      ]),
    ];
    final variables = mList(product['variableRows']);
    if (variables.isNotEmpty) {
      widgets.add(_card([
        pw.Text(
          'المواصفات والمتغيرات',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        for (final variable in variables) ...[
          _line(mStr(variable['label']), mStr(variable['value'])),
          if (images['path:${mStr(variable['imagePath'])}'] != null)
            _image(images['path:${mStr(variable['imagePath'])}'], '',
                height: 120),
        ],
      ]));
    }
    final pieces = mList(product['pieces']);
    if (pieces.isNotEmpty) {
      widgets.add(pw.Text(
        'القطع',
        style: pw.TextStyle(
          color: _ink,
          fontSize: 14,
          fontWeight: pw.FontWeight.bold,
        ),
      ));
      widgets.add(pw.SizedBox(height: 8));
      for (final piece in pieces) {
        final finalImages = ((piece['finalImages'] as List?) ?? const [])
            .map((path) => path.toString())
            .toList();
        widgets.add(_card([
          pw.Text(
            '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          _line('المنتج المرتبط', mStr(piece['linkedProductName'])),
          _line('المقاس', mStr(piece['size'])),
          _line('المتغيرات', mStr(piece['variables'])),
          _line('الاستبعادات', mStr(piece['exclusions'])),
          _line('ملاحظة المواصفات', mStr(piece['specNote'])),
          for (final path in finalImages)
            if (images['path:$path'] != null) ...[
              pw.SizedBox(height: 6),
              _image(images['path:$path'], '', height: 150),
            ],
        ]));
      }
    }
    final alternatives = mList(product['alternatives']);
    if (alternatives.isNotEmpty) {
      widgets.add(pw.Text(
        'بدائل المصنع',
        style: pw.TextStyle(
          color: _ink,
          fontSize: 14,
          fontWeight: pw.FontWeight.bold,
        ),
      ));
      widgets.add(pw.SizedBox(height: 8));
      for (final alternative in alternatives) {
        widgets.add(_card([
          pw.Text(
            '${mStr(alternative['name'])} · ${mStr(alternative['statusText'])}',
            style: pw.TextStyle(
              color: _ink,
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          _line('الملخص', mStr(alternative['summary'])),
          _line('التصنيع', mStr(alternative['manufacturing'])),
          _line('المدة',
              alternative['periodDays'] == null
                  ? ''
                  : '${mInt(alternative['periodDays'])} يوم'),
          _line('المتغيرات', mStr(alternative['variables'])),
          for (final image in mList(alternative['images']))
            if (images['path:${mStr(image['path'])}'] != null) ...[
              pw.SizedBox(height: 6),
              _image(images['path:${mStr(image['path'])}'], '',
                  height: 150),
            ],
        ]));
      }
    }
    final inquiries = mList(product['inquiries']);
    if (inquiries.isNotEmpty) {
      widgets.add(_card([
        pw.Text(
          'الاستفسارات',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        for (final inquiry in inquiries) ...[
          pw.SizedBox(height: 6),
          pw.Text(
            '${mStr(inquiry['target'])} · ${mStr(inquiry['side'])} · ${mStr(inquiry['by'])}',
            style: pw.TextStyle(color: _muted, fontSize: 10),
          ),
          pw.Text(
            mStr(inquiry['text']),
            style: pw.TextStyle(color: _ink, fontSize: 11, height: 1.6),
          ),
        ],
      ]));
    }
    return widgets;
  }

  List<pw.Widget> _pieceImages(
    Map<String, dynamic> product, {
    required String title,
    required String emptyText,
    required List<String> Function(Map<String, dynamic>) imagesOf,
    required Map<String, pw.MemoryImage> images,
  }) {
    final pieces = mList(product['pieces']);
    final widgets = <pw.Widget>[
      _title('$title — ${mStr(product['name'])}'),
    ];
    if (product['missingSize'] == true && title == 'رسم 2D') {
      widgets.add(_card([
        pw.Text(
          'تنبيه مقاس',
          style: pw.TextStyle(
            color: PdfColor.fromHex('#B3261E'),
            fontSize: 12.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.Text(
          'قطعة بلا مقاس في ملف العميل — راجع مهندس التنفيذ قبل التنفيذ',
          style: pw.TextStyle(color: _ink, fontSize: 11, height: 1.6),
        ),
      ]));
    }
    if (pieces.isEmpty) {
      widgets.add(_card([
        pw.Text(emptyText,
            style: pw.TextStyle(color: _muted, fontSize: 11)),
      ]));
    }
    for (final piece in pieces) {
      final paths = imagesOf(piece);
      widgets.add(_card([
        pw.Text(
          '${mStr(piece['name'])} × ${mStr(piece['quantityText'])}',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 12.5,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        _line('المقاس', mStr(piece['size'])),
        _line('المتغيرات', mStr(piece['variables'])),
        pw.SizedBox(height: 8),
        if (paths.isEmpty)
          _image(null, emptyText, height: 150)
        else
          for (final path in paths) ...[
            _image(images['path:$path'], emptyText, height: 190),
            pw.SizedBox(height: 8),
          ],
      ]));
    }
    return widgets;
  }

  List<pw.Widget> _approval() {
    final texts = ((data['approvalTexts'] as List?) ?? const [])
        .map((text) => text.toString())
        .toList();
    return [
      _title('اعتماد أمر التشغيل'),
      _card([
        _line('العميل', mStr(_customer['name']), strong: true),
        if (_isSelection) _line('نوع الورقة', 'منتجات مختارة'),
        _line('عنوان الاستلام', mStr(_customer['receiveAddress'])),
        _line(
            'تاريخ التسليم',
            mStr(_invoice['deliveryDate']).isEmpty
                ? ''
                : mDate(_invoice['deliveryDate']),
            strong: true),
      ]),
      _card([
        pw.Text(
          'الشروط',
          style: pw.TextStyle(
            color: _ink,
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        for (final text in texts) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            text,
            style: pw.TextStyle(color: _ink, fontSize: 12.5, height: 1.8),
          ),
        ],
      ]),
      _signatures(approval: true),
      pw.SizedBox(height: 10),
      pw.Text(
        'تاريخ الاعتماد:........ /........ /........',
        style: pw.TextStyle(color: _ink, fontSize: 12),
      ),
    ];
  }

  Future<Map<String, pw.MemoryImage>> _fetchImages() async {
    final urls = <String, String>{};
    for (final product in _products) {
      final approved =
          JobOrderModuleService.approvedThreeDUrl(product['approvedThreeD']);
      final hero = approved.isNotEmpty
          ? approved
          : JobOrderModuleService.productImageUrl(product['heroImageId']);
      if (hero.isNotEmpty) urls['hero:${mInt(product['productId'])}'] = hero;
      void addPath(dynamic path) {
        final raw = mStr(path);
        if (raw.isEmpty) return;
        urls['path:$raw'] = JobOrderModuleService.imageUrl(raw);
      }

      for (final variable in mList(product['variableRows'])) {
        addPath(variable['imagePath']);
      }
      for (final piece in mList(product['pieces'])) {
        for (final variable in mList(piece['variableRows'])) {
          addPath(variable['imagePath']);
        }
        for (final key in ['finalImages', 'drawingImages', 'manufacturingImages']) {
          for (final path in (piece[key] as List?) ?? const []) {
            addPath(path);
          }
        }
      }
      for (final alternative in mList(product['alternatives'])) {
        for (final image in mList(alternative['images'])) {
          addPath(image['path']);
        }
      }
    }
    final result = <String, pw.MemoryImage>{};
    await Future.wait(urls.entries.map((entry) async {
      try {
        final response = await http
            .get(
              Uri.parse(entry.value),
              headers: JobOrderModuleService.imageHeaders,
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          result[entry.key] = pw.MemoryImage(response.bodyBytes);
        }
      } catch (_) {
        // صورة متعذرة لا تُسقط الورقة كلها
      }
    }));
    return result;
  }
}
