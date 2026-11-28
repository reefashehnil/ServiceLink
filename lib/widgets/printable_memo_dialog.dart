import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/theme/app_colors.dart';

class PrintableMemoDialog extends StatefulWidget {
  final String accountType;
  final String name;
  final String phone;
  final String loginId;
  final String password;
  final List<String>? categories;
  final String city;
  final String area;

  const PrintableMemoDialog({
    super.key,
    required this.accountType,
    required this.name,
    required this.phone,
    required this.loginId,
    required this.password,
    required this.city,
    required this.area,
    this.categories,
  });

  @override
  State<PrintableMemoDialog> createState() => _PrintableMemoDialogState();
}

class _PrintableMemoDialogState extends State<PrintableMemoDialog> {
  bool _isGeneratingPdf = false;

  Future<pw.Document> _generatePdf() async {
    // Bengali-capable font (also covers English letters and numbers)
    final regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansBengali-Regular.ttf'));
    final bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSansBengali-Bold.ttf'));

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    final now = DateTime.now();
    final dateStr = '${now.day}/${now.month}/${now.year}';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (pw.Context ctx) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(20),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blueGrey800, width: 2),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Center(
                  child: pw.Text(
                    'SERVICELINK',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue800,
                    ),
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    'Official Account Confirmation Slip',
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Divider(thickness: 1),
                pw.SizedBox(height: 10),

                _buildPdfRow('Date Issued:', dateStr),
                _buildPdfRow('Account Type:', widget.accountType),
                _buildPdfRow('Full Name:', widget.name),
                _buildPdfRow('Phone Number:', widget.phone),
                _buildPdfRow('City:', widget.city),
                _buildPdfRow('Area:', widget.area),
                if (widget.categories != null && widget.categories!.isNotEmpty)
                  _buildPdfRow('Categories:', widget.categories!.join(', ')),

                pw.SizedBox(height: 14),
                pw.Divider(thickness: 1, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 10),

                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    border: pw.Border.all(color: PdfColors.blue800, width: 1.5),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'LOGIN CREDENTIALS',
                        style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue800,
                          fontSize: 11,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                      _buildPdfRow('Login ID/Email:', widget.loginId, isBold: true),
                      _buildPdfRow('Password:', widget.password, isBold: true),
                    ],
                  ),
                ),

                pw.Spacer(),
                pw.Divider(thickness: 0.5),
                pw.Center(
                  child: pw.Text(
                    'Please keep this memo safe. Contact admin for assistance.',
                    style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf;
  }

  pw.Widget _buildPdfRow(String label, String value, {bool isBold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 110,
            child: pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePrint() async {
    setState(() => _isGeneratingPdf = true);
    try {
      debugPrint('PRINT 1: building pdf');
      final pdf = await _generatePdf().timeout(const Duration(seconds: 15));
      final bytes = await pdf.save().timeout(const Duration(seconds: 15));
      debugPrint('PRINT 2: pdf ready, ${bytes.length} bytes');

      if (mounted) setState(() => _isGeneratingPdf = false);

      await Printing.layoutPdf(
        onLayout: (format) async => bytes,
        name: 'ServiceLink_Memo_${widget.phone}',
      );
      debugPrint('PRINT 3: print screen closed');
    } catch (e) {
      debugPrint('PRINT ERROR: $e');
      if (mounted) {
        setState(() => _isGeneratingPdf = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _handleShare() async {
    setState(() => _isGeneratingPdf = true);
    try {
      debugPrint('SHARE 1: building pdf');
      final pdf = await _generatePdf().timeout(const Duration(seconds: 15));
      final bytes = await pdf.save().timeout(const Duration(seconds: 15));
      debugPrint('SHARE 2: pdf ready, ${bytes.length} bytes');

      if (mounted) setState(() => _isGeneratingPdf = false);

      await Printing.sharePdf(
        bytes: bytes,
        filename: 'ServiceLink_Memo_${widget.phone}.pdf',
      );
    } catch (e) {
      debugPrint('SHARE ERROR: $e');
      if (mounted) {
        setState(() => _isGeneratingPdf = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share error: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final dateStr = '${now.day}/${now.month}/${now.year}';

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.18),
              blurRadius: 32,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── gradient header ──────────────────────────────
                _MemoHeader(accountType: widget.accountType, dateStr: dateStr),

                // ── info rows ────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionLabel(label: 'Account Details', icon: Icons.person_outline_rounded),
                      const SizedBox(height: 10),
                      _InfoCard(
                        children: [
                          _buildRow('Account', widget.accountType),
                          _buildRow('Name', widget.name),
                          _buildRow('Phone', widget.phone),
                          _buildRow('City', widget.city),
                          _buildRow('Area', widget.area),
                          if (widget.categories != null && widget.categories!.isNotEmpty)
                            _buildRow('Categories', widget.categories!.join(', ')),
                        ],
                      ),
                      const SizedBox(height: 16),

                      _SectionLabel(label: 'Login Credentials', icon: Icons.lock_outline_rounded),
                      const SizedBox(height: 10),
                      _CredentialsCard(
                        loginId: widget.loginId,
                        password: widget.password,
                      ),
                      const SizedBox(height: 16),

                      // ── action buttons ───────────────────────
                      if (_isGeneratingPdf)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: CircularProgressIndicator(color: AppColors.primary),
                          ),
                        )
                      else
                        Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _GradientButton(
                                    icon: Icons.print_rounded,
                                    label: 'Print Memo',
                                    onPressed: _handlePrint,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _OutlineButton(
                                    icon: Icons.share_rounded,
                                    label: 'Share PDF',
                                    onPressed: _handleShare,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                              child: const Text('Close', style: TextStyle(fontSize: 13)),
                            ),
                          ],
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Text(':', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fancy UI sub-widgets (visual only, no logic)
// ---------------------------------------------------------------------------

const _kGradient = LinearGradient(
  colors: [AppColors.primary, AppColors.secondary],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Gradient header with animated drifting bubbles, logo and title.
class _MemoHeader extends StatefulWidget {
  final String accountType;
  final String dateStr;
  const _MemoHeader({required this.accountType, required this.dateStr});

  @override
  State<_MemoHeader> createState() => _MemoHeaderState();
}

class _MemoHeaderState extends State<_MemoHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        return Container(
          height: 148,
          decoration: const BoxDecoration(
            gradient: _kGradient,
          ),
          child: Stack(
            children: [
              // floating bubbles
              ...List.generate(5, (i) {
                final angle = 2 * math.pi * (_c.value + i / 5);
                final positions = [
                  const Offset(0.12, 0.25),
                  const Offset(0.78, 0.18),
                  const Offset(0.55, 0.72),
                  const Offset(0.88, 0.78),
                  const Offset(0.30, 0.80),
                ];
                final radii = [28.0, 40.0, 22.0, 32.0, 16.0];
                return Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _BubblePainter(
                        frac: positions[i],
                        radius: radii[i],
                        angle: angle,
                      ),
                    ),
                  ),
                );
              }),
              // badge: "Account Created" top-right
              Positioned(
                top: 12,
                right: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    '✓ Created',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              // centre content
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 12),
                    // logo circle
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 14,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'SERVICELINK',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Account Confirmation Memo',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BubblePainter extends CustomPainter {
  final Offset frac;
  final double radius;
  final double angle;
  _BubblePainter({required this.frac, required this.radius, required this.angle});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final dx = math.sin(angle) * 10;
    final dy = math.cos(angle) * 8;
    canvas.drawCircle(
      Offset(size.width * frac.dx + dx, size.height * frac.dy + dy),
      radius,
      Paint()..color = Colors.white.withValues(alpha: 0.10),
    );
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) => old.angle != angle;
}

/// Small bold section heading with an icon.
class _SectionLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  const _SectionLabel({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            gradient: _kGradient,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.white, size: 15),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// White rounded card holding any list of children.
class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }
}

/// Highlighted credentials card with gradient left edge strip.
class _CredentialsCard extends StatelessWidget {
  final String loginId;
  final String password;
  const _CredentialsCard({required this.loginId, required this.password});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: const BorderSide(color: AppColors.primary, width: 4),
          top: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
          right: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
          bottom: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, size: 14, color: AppColors.primary),
              const SizedBox(width: 5),
              Text(
                'KEEP THIS SAFE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary.withValues(alpha: 0.85),
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CredentialRow(label: 'Login ID', value: loginId),
          const SizedBox(height: 4),
          _CredentialRow(label: 'Password', value: password),
        ],
      ),
    );
  }
}

class _CredentialRow extends StatelessWidget {
  final String label;
  final String value;
  const _CredentialRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 70,
          child: Text(
            '$label :',
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}

/// Full-width gradient action button with icon.
class _GradientButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const _GradientButton({required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Ink(
          decoration: BoxDecoration(
            gradient: _kGradient,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: 17),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined share button.
class _OutlineButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const _OutlineButton({required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary, width: 1.4),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}