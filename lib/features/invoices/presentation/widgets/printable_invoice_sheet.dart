import 'package:flutter/material.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../data/models/invoice_export_payload.dart';

/// Fixed-width (820px) white printable invoice replica matching `docs/Invoice.png`.
///
/// Uses crisp `#FFFFFF` paper, `#111827` primary ink, `#E5E7EB` table headers,
/// and strict integer-cent formatting via [CurrencyFormatter.formatIdr].
class PrintableInvoiceSheet extends StatelessWidget {
  const PrintableInvoiceSheet({
    super.key,
    required this.payload,
    this.boundaryKey,
  });

  final InvoiceExportPayload payload;
  final GlobalKey? boundaryKey;

  static const double sheetWidth = 820.0;
  static const Color _paper = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF111827);
  static const Color _headerFill = Color(0xFFE5E7EB);
  static const Color _gridBorder = Color(0xFF9CA3AF);

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Formats [date] as `dd-MMM-yyyy` (e.g. `11-Jan-2022`).
  static String formatDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = _months[local.month - 1];
    final year = local.year.toString();
    return '$day-$month-$year';
  }

  /// Formats non-currency integers using Indonesian dot-grouping (e.g. `54521` -> `54.521`).
  static String formatGroupedNumber(int value) {
    final isNegative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return isNegative ? '-${buffer.toString()}' : buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = Container(
      width: sheetWidth,
      color: _paper,
      padding: const EdgeInsets.all(24.0),
      child: DefaultTextStyle(
        style: const TextStyle(color: _ink, fontSize: 11, height: 1.3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopHeader(),
            const SizedBox(height: 8),
            Container(height: 2.0, color: _ink),
            const SizedBox(height: 6),
            _buildInvoiceNumberRow(),
            const SizedBox(height: 6),
            _buildMetadataGrid(),
            const SizedBox(height: 10),
            _buildLaborSection(),
            const SizedBox(height: 10),
            _buildPartsSection(),
            const SizedBox(height: 8),
            _buildSubtotalRuleStrip(),
            const SizedBox(height: 10),
            _buildMiddleSplitSummary(),
            const SizedBox(height: 14),
            _buildFooterColumns(),
            const SizedBox(height: 14),
            _buildBottomSignoff(),
          ],
        ),
      ),
    );

    if (boundaryKey != null) {
      return RepaintBoundary(key: boundaryKey, child: sheet);
    }
    return sheet;
  }

  Widget _buildTopHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CustomPaint(
                key: const Key('invoice_car_emblem'),
                size: const Size(76, 54),
                painter: _WorkshopCarEmblemPainter(),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payload.workshop.name.toUpperCase(),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      payload.workshop.address,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      'Telp : ${payload.workshop.phone}',
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
          decoration: BoxDecoration(
            color: _paper,
            border: Border.all(color: _ink, width: 1.5),
          ),
          child: const Text(
            'INVOICE',
            style: TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInvoiceNumberRow() {
    final cleanNumber = payload.invoiceNumber.replaceFirst(RegExp(r'^#'), '');
    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        'No. Invoice: #$cleanNumber',
        style: const TextStyle(
          color: _ink,
          fontSize: 14,
          fontWeight: FontWeight.w800,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }

  Widget _buildMetadataGrid() {
    final yearLabel = payload.year != null && payload.year! > 0
        ? '${payload.year}'
        : '-';
    final mileageLabel = formatGroupedNumber(payload.currentMileage);

    return Table(
      border: TableBorder.all(color: _gridBorder, width: 1.0),
      columnWidths: const {
        0: FlexColumnWidth(1.05),
        1: FlexColumnWidth(1.50),
        2: FlexColumnWidth(0.95),
        3: FlexColumnWidth(1.75),
        4: FlexColumnWidth(0.95),
        5: FlexColumnWidth(1.40),
        6: FlexColumnWidth(0.95),
        7: FlexColumnWidth(1.65),
      },
      children: [
        TableRow(
          children: [
            _metaLabelCell('No. WO'),
            _metaValueCell(payload.orderNumber),
            _metaLabelCell('Tgl WO'),
            _metaValueCell(formatDate(payload.orderCreatedAt)),
            _metaLabelCell('Selesai'),
            _metaValueCell(formatDate(payload.orderCompletedAt)),
            _metaLabelCell('Tgl:'),
            _metaValueCell(
              formatDate(payload.issuedAt),
              isBold: true,
              align: TextAlign.right,
            ),
          ],
        ),
        TableRow(
          children: [
            _metaLabelCell('ID Customer'),
            _metaValueCell(payload.customerCode),
            _metaLabelCell('Pemilik'),
            _metaValueCell(payload.customerName),
            _metaLabelCell('Nopol'),
            _metaValueCell(payload.licensePlate),
            _metaLabelCell('Unit'),
            _metaValueCell(payload.vehicleUnit),
          ],
        ),
        TableRow(
          children: [
            _metaLabelCell('Thn'),
            _metaValueCell(yearLabel),
            _metaLabelCell('Type (cc)'),
            _metaValueCell(payload.engineType),
            _metaLabelCell('No. STNK'),
            _metaValueCell(payload.vin),
            _metaLabelCell('KM Akhir'),
            _metaValueCell(mileageLabel),
          ],
        ),
      ],
    );
  }

  Widget _metaLabelCell(String text) {
    return Container(
      color: _headerFill,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Text(
        text,
        style: const TextStyle(
          color: _ink,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }

  Widget _metaValueCell(
    String text, {
    bool isBold = false,
    TextAlign align = TextAlign.left,
  }) {
    return Container(
      color: _paper,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Text(
        text.trim().isEmpty ? '-' : text,
        textAlign: align,
        style: TextStyle(
          color: _ink,
          fontSize: 10.5,
          fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    );
  }

  Widget _buildLaborSection() {
    final rows = <TableRow>[
      TableRow(
        decoration: const BoxDecoration(color: _headerFill),
        children: [
          _tableHeaderCell('NO', align: TextAlign.center),
          _tableHeaderCell('KODE'),
          _tableHeaderCell('ITEM JASA/LAYANAN'),
          _tableHeaderCell('MEKANIK'),
          _tableHeaderCell('QTY', align: TextAlign.center),
          _tableHeaderCell('@HARGA', align: TextAlign.right),
          _tableHeaderCell('DISC (Rp)', align: TextAlign.right),
          _tableHeaderCell('SUBTOTAL', align: TextAlign.right),
        ],
      ),
    ];

    if (payload.laborItems.isEmpty) {
      rows.add(
        TableRow(
          children: [
            _tableBodyCell('-', align: TextAlign.center),
            _tableBodyCell('-'),
            _tableBodyCell('-'),
            _tableBodyCell('-'),
            _tableBodyCell('0', align: TextAlign.center),
            _tableBodyCell('-', align: TextAlign.right),
            _tableBodyCell(
              CurrencyFormatter.formatIdr(0),
              align: TextAlign.right,
            ),
            _tableBodyCell(
              CurrencyFormatter.formatIdr(0),
              align: TextAlign.right,
            ),
          ],
        ),
      );
    } else {
      for (final item in payload.laborItems) {
        rows.add(
          TableRow(
            children: [
              _tableBodyCell('${item.seq}', align: TextAlign.center),
              _tableBodyCell(item.code),
              _tableBodyCell(item.description),
              _tableBodyCell(item.mechanicName),
              _tableBodyCell('${item.quantity}', align: TextAlign.center),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.unitPriceCents),
                align: TextAlign.right,
              ),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.discountCents),
                align: TextAlign.right,
              ),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.lineTotalCents),
                align: TextAlign.right,
              ),
            ],
          ),
        );
      }
    }

    rows.add(
      TableRow(
        decoration: const BoxDecoration(color: _headerFill),
        children: [
          _tableFooterCell(''),
          _tableFooterCell(''),
          _tableFooterCell('Total Qty / Total Jasa', align: TextAlign.right),
          _tableFooterCell(''),
          _tableFooterCell('${payload.totalLaborQty}', align: TextAlign.center),
          _tableFooterCell('-', align: TextAlign.center),
          _tableFooterCell(
            CurrencyFormatter.formatIdr(payload.totalLaborDiscountCents),
            align: TextAlign.right,
          ),
          _tableFooterCell(
            CurrencyFormatter.formatIdr(payload.totalLaborLineCents),
            align: TextAlign.right,
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Item Layanan/Jasa/Service:',
          style: TextStyle(
            color: _ink,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 3),
        Table(
          border: TableBorder.all(color: _gridBorder, width: 1.0),
          columnWidths: const {
            0: FlexColumnWidth(0.45),
            1: FlexColumnWidth(1.05),
            2: FlexColumnWidth(2.70),
            3: FlexColumnWidth(1.45),
            4: FlexColumnWidth(0.55),
            5: FlexColumnWidth(1.15),
            6: FlexColumnWidth(0.95),
            7: FlexColumnWidth(1.25),
          },
          children: rows,
        ),
      ],
    );
  }

  Widget _buildPartsSection() {
    final rows = <TableRow>[
      TableRow(
        decoration: const BoxDecoration(color: _headerFill),
        children: [
          _tableHeaderCell('NO', align: TextAlign.center),
          _tableHeaderCell('KODE / ID_PART'),
          _tableHeaderCell('ITEM BRG/SPAREPART'),
          _tableHeaderCell('QTY', align: TextAlign.center),
          _tableHeaderCell('@HARGA', align: TextAlign.right),
          _tableHeaderCell('DISC (Rp)', align: TextAlign.right),
          _tableHeaderCell('SUBTOTAL', align: TextAlign.right),
        ],
      ),
    ];

    if (payload.partItems.isEmpty) {
      rows.add(
        TableRow(
          children: [
            _tableBodyCell('-', align: TextAlign.center),
            _tableBodyCell('-'),
            _tableBodyCell('-'),
            _tableBodyCell('0', align: TextAlign.center),
            _tableBodyCell('-', align: TextAlign.right),
            _tableBodyCell(
              CurrencyFormatter.formatIdr(0),
              align: TextAlign.right,
            ),
            _tableBodyCell(
              CurrencyFormatter.formatIdr(0),
              align: TextAlign.right,
            ),
          ],
        ),
      );
    } else {
      for (final item in payload.partItems) {
        rows.add(
          TableRow(
            children: [
              _tableBodyCell('${item.seq}', align: TextAlign.center),
              _tableBodyCell(item.code),
              _tableBodyCell(item.description),
              _tableBodyCell('${item.quantity}', align: TextAlign.center),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.unitPriceCents),
                align: TextAlign.right,
              ),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.discountCents),
                align: TextAlign.right,
              ),
              _tableBodyCell(
                CurrencyFormatter.formatIdr(item.lineTotalCents),
                align: TextAlign.right,
              ),
            ],
          ),
        );
      }
    }

    rows.add(
      TableRow(
        decoration: const BoxDecoration(color: _headerFill),
        children: [
          _tableFooterCell(''),
          _tableFooterCell(''),
          _tableFooterCell(
            'Total Qty / Total Sparepart',
            align: TextAlign.right,
          ),
          _tableFooterCell('${payload.totalPartsQty}', align: TextAlign.center),
          _tableFooterCell('-', align: TextAlign.center),
          _tableFooterCell(
            CurrencyFormatter.formatIdr(payload.totalPartsDiscountCents),
            align: TextAlign.right,
          ),
          _tableFooterCell(
            CurrencyFormatter.formatIdr(payload.totalPartsLineCents),
            align: TextAlign.right,
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Item Brg/Sparepart:',
          style: TextStyle(
            color: _ink,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 3),
        Table(
          border: TableBorder.all(color: _gridBorder, width: 1.0),
          columnWidths: const {
            0: FlexColumnWidth(0.45),
            1: FlexColumnWidth(1.50),
            2: FlexColumnWidth(3.70),
            3: FlexColumnWidth(0.55),
            4: FlexColumnWidth(1.15),
            5: FlexColumnWidth(0.95),
            6: FlexColumnWidth(1.25),
          },
          children: rows,
        ),
      ],
    );
  }

  Widget _tableHeaderCell(String text, {TextAlign align = TextAlign.left}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          color: _ink,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _tableBodyCell(String text, {TextAlign align = TextAlign.left}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          color: _ink,
          fontSize: 10.5,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }

  Widget _tableFooterCell(String text, {TextAlign align = TextAlign.left}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          color: _ink,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildSubtotalRuleStrip() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 2.0, color: _ink),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                'SUBTOTAL JASA: ${CurrencyFormatter.formatIdr(payload.subtotalLaborCents)}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(width: 28),
              Text(
                'SUBTOTAL SPAREPART: ${CurrencyFormatter.formatIdr(payload.subtotalPartsCents)}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        Container(height: 2.0, color: _ink),
      ],
    );
  }

  Widget _buildMiddleSplitSummary() {
    final String bayarLabel;
    final String bayarValue;
    if (payload.changeGivenCents > 0) {
      final tendered = payload.cashTenderedCents > 0
          ? payload.cashTenderedCents
          : payload.amountPaidCents;
      bayarLabel = 'BAYAR & Kembali';
      bayarValue =
          '${CurrencyFormatter.formatIdr(tendered)} | ${CurrencyFormatter.formatIdr(payload.changeGivenCents)}';
    } else if (payload.balanceDueCents > 0) {
      bayarLabel = 'BAYAR & Sisa Tagihan';
      bayarValue =
          '${CurrencyFormatter.formatIdr(payload.amountPaidCents)} | ${CurrencyFormatter.formatIdr(payload.balanceDueCents)}';
    } else {
      bayarLabel = 'BAYAR & Kembali';
      bayarValue =
          '${CurrencyFormatter.formatIdr(payload.amountPaidCents)} | Rp 0';
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildNoteLine('Mekanik:', payload.mechanicsJoined),
              _buildNoteLine('Keterangan:', payload.notes),
              if (payload.transactionChannelLabel.isNotEmpty)
                _buildNoteLine('Channel:', payload.transactionChannelLabel),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: _gridBorder, width: 1.0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Keluhan:',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        payload.complaintSummary,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 10.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 9,
          child: Table(
            border: TableBorder.all(color: _ink, width: 1.0),
            columnWidths: const {
              0: FlexColumnWidth(1.15),
              1: FlexColumnWidth(1.10),
            },
            children: [
              _summaryBoxRow(
                'SUBTOTAL',
                CurrencyFormatter.formatIdr(payload.subtotalCents),
                isBoldLabel: true,
                isBoldValue: true,
              ),
              _summaryBoxRow(
                'PPn (${formatTaxPercent(payload.taxPercent)}%)',
                CurrencyFormatter.formatIdr(payload.taxAmountCents),
                isBoldLabel: true,
                isBoldValue: true,
              ),
              _summaryBoxRow(
                'DISKON',
                CurrencyFormatter.formatIdr(payload.discountCents),
                isBoldLabel: true,
                isBoldValue: true,
              ),
              if (payload.insuranceCoverageCents > 0)
                _summaryBoxRow(
                  'ASURANSI',
                  '-${CurrencyFormatter.formatIdr(payload.insuranceCoverageCents)}',
                  isBoldLabel: true,
                  isBoldValue: true,
                ),
              if (payload.depositAppliedCents > 0)
                _summaryBoxRow(
                  'DEPOSIT',
                  '-${CurrencyFormatter.formatIdr(payload.depositAppliedCents)}',
                  isBoldLabel: true,
                  isBoldValue: true,
                ),
              _summaryBoxRow(
                'TOTAL TAGIHAN',
                CurrencyFormatter.formatIdr(payload.totalAmountCents),
                isBoldLabel: true,
                isBoldValue: true,
              ),
              _summaryBoxRow(
                bayarLabel,
                bayarValue,
                isBoldLabel: true,
                isBoldValue: true,
              ),
              _summaryBoxRow(
                'PAYMENT METHOD :',
                payload.paymentMethodLabel,
                isBoldLabel: true,
                isBoldValue: true,
                valueAlign: TextAlign.left,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNoteLine(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _gridBorder, width: 1.0)),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: _ink, fontSize: 10.5),
          children: [
            TextSpan(
              text: '$label ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  TableRow _summaryBoxRow(
    String label,
    String value, {
    bool isBoldLabel = false,
    bool isBoldValue = false,
    TextAlign valueAlign = TextAlign.right,
  }) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              color: _ink,
              fontSize: 10.5,
              fontWeight: isBoldLabel ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Text(
            value,
            textAlign: valueAlign,
            style: TextStyle(
              color: _ink,
              fontSize: 10.5,
              fontWeight: isBoldValue ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooterColumns() {
    final nextDateText = payload.nextServiceDueDate != null
        ? formatDate(payload.nextServiceDueDate!)
        : '-';
    final nextKmText = formatGroupedNumber(payload.nextServiceDueMileage);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 10,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Garansi Service:',
                style: TextStyle(
                  color: _ink,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                payload.workshop.warrantyNotes,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 10.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 175,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: _gridBorder, width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: const BoxDecoration(
                    color: _headerFill,
                    border: Border(
                      bottom: BorderSide(color: _gridBorder, width: 1.0),
                    ),
                  ),
                  child: const Text(
                    'SERVICE KEMBALI:',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Table(
                  border: const TableBorder(
                    horizontalInside: BorderSide(
                      color: _gridBorder,
                      width: 1.0,
                    ),
                    verticalInside: BorderSide(color: _gridBorder, width: 1.0),
                  ),
                  columnWidths: const {
                    0: FixedColumnWidth(46),
                    1: FlexColumnWidth(),
                  },
                  children: [
                    TableRow(
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          child: Text(
                            'Tgl',
                            style: TextStyle(color: _ink, fontSize: 10.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          child: Text(
                            nextDateText,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TableRow(
                      children: [
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          child: Text(
                            'KM',
                            style: TextStyle(color: _ink, fontSize: 10.5),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 5,
                          ),
                          child: Text(
                            nextKmText,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 11,
          child: Table(
            border: TableBorder.all(color: _gridBorder, width: 1.0),
            children: [
              TableRow(
                decoration: const BoxDecoration(color: _headerFill),
                children: const [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Text(
                      'Customer:',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    child: Text(
                      'Adm/Ksr:',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              TableRow(
                children: [
                  Container(
                    height: 64,
                    padding: const EdgeInsets.all(6),
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      '( ${payload.customerName.toUpperCase()} )',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _ink, fontSize: 10),
                    ),
                  ),
                  Container(
                    height: 64,
                    padding: const EdgeInsets.all(6),
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      '( ${payload.adminName.toUpperCase()} )',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _ink, fontSize: 10),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomSignoff() {
    return Column(
      children: [
        const Text(
          '*****',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _ink,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          payload.workshop.footerNote,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _ink,
            fontSize: 10.5,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}

/// Custom-painted geometric front-facing car silhouette emblem matching `docs/Invoice.png`.
class _WorkshopCarEmblemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final darkPaint = Paint()
      ..color = const Color(0xFF1F2937)
      ..style = PaintingStyle.fill;

    final outlinePaint = Paint()
      ..color = const Color(0xFF111827)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;

    final whitePaint = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill;

    final accentPaint = Paint()
      ..color = const Color(0xFFE5483B)
      ..style = PaintingStyle.fill;

    // Tires at bottom left & right
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.08, h * 0.66, w * 0.14, h * 0.18),
        const Radius.circular(2),
      ),
      darkPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.78, h * 0.66, w * 0.14, h * 0.18),
        const Radius.circular(2),
      ),
      darkPaint,
    );

    // Roof / cabin outline
    final cabinPath = Path()
      ..moveTo(w * 0.14, h * 0.34)
      ..lineTo(w * 0.24, h * 0.10)
      ..quadraticBezierTo(w * 0.50, h * 0.04, w * 0.76, h * 0.10)
      ..lineTo(w * 0.86, h * 0.34)
      ..close();
    canvas.drawPath(cabinPath, outlinePaint);

    // Side mirrors
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.03, h * 0.28, w * 0.10, h * 0.08),
        const Radius.circular(2),
      ),
      darkPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.87, h * 0.28, w * 0.10, h * 0.08),
        const Radius.circular(2),
      ),
      darkPaint,
    );

    // Main front hood & bumper silhouette
    final bodyPath = Path()
      ..moveTo(w * 0.10, h * 0.35)
      ..lineTo(w * 0.90, h * 0.35)
      ..lineTo(w * 0.94, h * 0.56)
      ..lineTo(w * 0.90, h * 0.72)
      ..lineTo(w * 0.10, h * 0.72)
      ..lineTo(w * 0.06, h * 0.56)
      ..close();
    canvas.drawPath(bodyPath, darkPaint);

    // Left & right angular headlights
    final leftLight = Path()
      ..moveTo(w * 0.14, h * 0.43)
      ..lineTo(w * 0.30, h * 0.47)
      ..lineTo(w * 0.26, h * 0.55)
      ..lineTo(w * 0.13, h * 0.52)
      ..close();
    canvas.drawPath(leftLight, whitePaint);

    final rightLight = Path()
      ..moveTo(w * 0.86, h * 0.43)
      ..lineTo(w * 0.70, h * 0.47)
      ..lineTo(w * 0.74, h * 0.55)
      ..lineTo(w * 0.87, h * 0.52)
      ..close();
    canvas.drawPath(rightLight, whitePaint);

    // Center grille bars
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.35, h * 0.49, w * 0.30, h * 0.045),
        const Radius.circular(1.5),
      ),
      whitePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.38, h * 0.58, w * 0.24, h * 0.045),
        const Radius.circular(1.5),
      ),
      whitePaint,
    );

    // Accent motorsport stripe below emblem
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.06, h * 0.88, w * 0.88, h * 0.08),
        const Radius.circular(1.5),
      ),
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
