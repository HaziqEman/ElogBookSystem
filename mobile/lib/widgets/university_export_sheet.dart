import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/mobile_api.dart';
import '../services/pdf_exporter.dart';
import 'app_status_dialog.dart';
import 'whatsapp_media_preview.dart';

const _blue = Color(0xFF0058BC);
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _line = Color(0xFFE3E8F2);

/// Modal bottom sheet matching Laravel web's "University Information" PDF export modal.
class UniversityExportSheet extends StatefulWidget {
  const UniversityExportSheet({required this.api, super.key});

  final MobileApi api;

  @override
  State<UniversityExportSheet> createState() => _UniversityExportSheetState();
}

class _UniversityExportSheetState extends State<UniversityExportSheet> {
  static const int _maxLogoBytes = 2 * 1024 * 1024;

  final _nameController = TextEditingController();
  final _orgAddressController = TextEditingController();
  final _departmentController = TextEditingController();

  bool _loading = true;
  bool _submitting = false;
  bool _endpointFallback = false;
  String _mode = 'existing';
  int? _selectedUniversityId;
  MobileUpload? _newLogo;
  String? _error;
  List<JsonMap> _universities = [];

  @override
  void initState() {
    super.initState();
    _loadUniversityInfo();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _orgAddressController.dispose();
    _departmentController.dispose();
    super.dispose();
  }

  Future<void> _loadUniversityInfo() async {
    try {
      final res = await widget.api.universityInfo();
      if (!mounted) return;
      final student = res['student'] is Map
          ? Map<String, dynamic>.from(res['student'] as Map)
          : <String, dynamic>{};
      final rawList = (res['universities'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final selectedId = (student['university_id'] as num?)?.toInt();
      setState(() {
        _universities = rawList;
        _selectedUniversityId =
            rawList.any(
              (u) => (u['university_id'] as num?)?.toInt() == selectedId,
            )
            ? selectedId
            : null;
        _orgAddressController.text =
            student['organization_address'] as String? ?? '';
        _departmentController.text = student['department'] as String? ?? '';
        _loading = false;
      });
    } on MobileApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _endpointFallback = err.statusCode == 404;
        _error = err.statusCode == 404 ? null : err.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _endpointFallback = true;
        _loading = false;
      });
    }
  }

  String? _resolveLogoUrl(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.hasAuthority) return trimmed;
    final base = Uri.tryParse(widget.api.serverUrl);
    if (base == null) return trimmed;
    return base.resolve(trimmed).toString();
  }

  JsonMap? get _selectedUniversity {
    final id = _selectedUniversityId;
    if (id == null) return null;
    for (final uni in _universities) {
      if ((uni['university_id'] as num?)?.toInt() == id) return uni;
    }
    return null;
  }

  List<JsonMap> get _suggestions {
    final term = _nameController.text.trim().toLowerCase();
    if (term.length < 2) return const [];
    return _universities
        .where((u) => (u['name'] as String? ?? '').toLowerCase().contains(term))
        .take(4)
        .toList();
  }

  Future<void> _pickLogo() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;
      final lower = picked.name.toLowerCase();
      if (!(lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp'))) {
        setState(() => _error = 'The logo must be a PNG, JPG or WebP image.');
        return;
      }
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxLogoBytes) {
        setState(() => _error = 'The logo must be 2 MB or smaller.');
        return;
      }
      setState(() {
        _newLogo = MobileUpload(name: picked.name, bytes: bytes);
        _error = null;
      });
    } catch (err) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(
        err,
        fallback: 'Could not select that logo. Please try another image.',
      );
      setState(() => _error = msg);
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Could not select logo',
          message: msg,
        ),
      );
    }
  }

  Future<void> _saveAndExport() async {
    if (_submitting) return;
    if (!_endpointFallback) {
      if (_mode == 'existing' && _selectedUniversityId == null) {
        setState(
          () => _error = 'Please choose or add your university before exporting.',
        );
        return;
      }
      if (_mode == 'new') {
        if (_nameController.text.trim().length < 2) {
          setState(() => _error = 'Please enter the university name.');
          return;
        }
        if (_newLogo == null) {
          setState(() => _error = 'Please upload the university logo.');
          return;
        }
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (!_endpointFallback) {
        await widget.api.saveUniversity(
          mode: _mode,
          universityId: _mode == 'existing' ? _selectedUniversityId : null,
          name: _mode == 'new' ? _nameController.text.trim() : null,
          logo: _mode == 'new' ? _newLogo : null,
          organizationAddress: _orgAddressController.text.trim(),
          department: _departmentController.text.trim(),
          export: true,
        );
      }

      final pdf = await widget.api.downloadLogbookPdf();
      var openedInlineFallback = false;
      try {
        await shareOrDownloadPdf(pdf.bytes, pdf.filename);
      } on MissingPluginException {
        openedInlineFallback = true;
      }

      if (!mounted) return;
      final rootNav = Navigator.of(context, rootNavigator: true);
      Navigator.pop(context, true);

      if (openedInlineFallback) {
        rootNav.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ChatDocumentViewer(
              name: pdf.filename,
              mime: 'application/pdf',
              initialBytes: pdf.bytes,
            ),
          ),
        );
      } else {
        unawaited(
          showAppStatusDialog(
            rootNav.context,
            tone: AppStatusTone.success,
            title: 'PDF Exported',
            message: 'Logbook PDF exported.',
            autoDismiss: true,
          ),
        );
      }
    } catch (err) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(err, fallback: 'Could not export PDF.');
      setState(() => _error = msg);
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Export Failed',
          message: msg,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _fieldDecoration({String? hintText}) => InputDecoration(
    hintText: hintText,
    hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _blue, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final selectedUni = _selectedUniversity;
    final logoUrl = _resolveLogoUrl(selectedUni?['logo_url'] as String?);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Material(
          key: const Key('university-export-sheet'),
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD1D5DB),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'University Information',
                                  style: TextStyle(
                                    fontFamily: 'Jost',
                                    color: _ink,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Confirm your university before exporting. It will appear on your logbook PDF.',
                                  style: TextStyle(
                                    fontFamily: 'InstrumentSans',
                                    color: _mute,
                                    fontSize: 13.5,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: const Key('uni-close'),
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded, color: _mute),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _line),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                          children: [
                            if (_endpointFallback)
                              Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  8,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE5F0FF),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.info_outline_rounded,
                                      size: 18,
                                      color: _blue,
                                    ),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'University list is waiting for server update — tap Retry once deployed, or export PDF below.',
                                        style: TextStyle(
                                          color: _blue,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      key: const Key('uni-retry-load'),
                                      onPressed: () {
                                        setState(() {
                                          _loading = true;
                                          _endpointFallback = false;
                                        });
                                        _loadUniversityInfo();
                                      },
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            if (_error != null)
                              Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFE5E5),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: Color(0xFF93000A),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF1F7),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _SegmentBtn(
                                      key: const Key('uni-tab-existing'),
                                      label: 'Choose existing',
                                      selected: _mode == 'existing',
                                      onTap: () => setState(() {
                                        _mode = 'existing';
                                        _error = null;
                                      }),
                                    ),
                                  ),
                                  Expanded(
                                    child: _SegmentBtn(
                                      key: const Key('uni-tab-new'),
                                      label: 'Add new',
                                      selected: _mode == 'new',
                                      onTap: () => setState(() {
                                        _mode = 'new';
                                        _error = null;
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            if (_mode == 'existing') ...[
                              const _FieldLabel('University'),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<int>(
                                key: const Key('uni-select'),
                                initialValue: _selectedUniversityId,
                                isExpanded: true,
                                decoration: _fieldDecoration(),
                                hint: const Text('Select your university'),
                                selectedItemBuilder: (context) => _universities
                                    .map((uni) {
                                      final name = uni['name'] as String? ?? '';
                                      final verified =
                                          uni['is_verified'] != false;
                                      return Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          verified
                                              ? name
                                              : '$name (pending approval)',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    })
                                    .toList(),
                                items: _universities.map((uni) {
                                  final id = (uni['university_id'] as num)
                                      .toInt();
                                  final name = uni['name'] as String? ?? '';
                                  final verified = uni['is_verified'] != false;
                                  final itemLogo = _resolveLogoUrl(
                                    uni['logo_url'] as String?,
                                  );
                                  return DropdownMenuItem<int>(
                                    value: id,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF7F8FB),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            border: Border.all(color: _line),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: itemLogo != null
                                              ? Image.network(
                                                  itemLogo,
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, _, _) =>
                                                      const Icon(
                                                        Icons
                                                            .account_balance_rounded,
                                                        size: 14,
                                                        color: Color(
                                                          0xFF94A3B8,
                                                        ),
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons.account_balance_rounded,
                                                  size: 14,
                                                  color: Color(0xFF94A3B8),
                                                ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            verified
                                                ? name
                                                : '$name (pending approval)',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                                onChanged: (value) => setState(() {
                                  _selectedUniversityId = value;
                                  _error = null;
                                }),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF7F8FB),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: _line),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child:
                                        (logoUrl != null &&
                                            logoUrl.trim().isNotEmpty)
                                        ? Padding(
                                            padding: const EdgeInsets.all(6),
                                            child: Image.network(
                                              logoUrl,
                                              fit: BoxFit.contain,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                    Icons
                                                        .account_balance_rounded,
                                                    color: Color(0xFF94A3B8),
                                                  ),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.account_balance_rounded,
                                            color: Color(0xFF94A3B8),
                                          ),
                                  ),
                                  const SizedBox(width: 14),
                                  const Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'University logo',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: _ink,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Automatically retrieved from university records',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: _mute,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              const _FieldLabel('University name'),
                              const SizedBox(height: 6),
                              TextField(
                                key: const Key('uni-name'),
                                controller: _nameController,
                                onChanged: (_) => setState(() {}),
                                decoration: _fieldDecoration(
                                  hintText: 'Enter university name',
                                ),
                              ),
                              if (_suggestions.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF7F8FB),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: _line),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Did you mean one of these?',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: _mute,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: _suggestions
                                            .map(
                                              (uni) => ActionChip(
                                                label: Text(
                                                  uni['name'] as String? ?? '',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                onPressed: () => setState(() {
                                                  _mode = 'existing';
                                                  _selectedUniversityId =
                                                      (uni['university_id']
                                                              as num)
                                                          .toInt();
                                                }),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              const _FieldLabel('University logo'),
                              const SizedBox(height: 6),
                              InkWell(
                                key: const Key('uni-logo-upload'),
                                onTap: _pickLogo,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 20,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF7F8FB),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: _line),
                                  ),
                                  child: Column(
                                    children: [
                                      if (_newLogo != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 10,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            child: Image.memory(
                                              _newLogo!.bytes,
                                              width: 64,
                                              height: 64,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        )
                                      else
                                        const Icon(
                                          Icons.cloud_upload_outlined,
                                          size: 28,
                                          color: _mute,
                                        ),
                                      const SizedBox(height: 6),
                                      Text(
                                        _newLogo?.name ??
                                            'Upload university logo',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: _ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'PNG, JPG or WebP · Maximum 2 MB',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _mute,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'New universities are shown to other students after an admin approves them.',
                                style: TextStyle(fontSize: 12, color: _mute),
                              ),
                            ],
                            const SizedBox(height: 18),
                            const Divider(height: 1, color: _line),
                            const SizedBox(height: 16),
                            const Text(
                              'Internship placement',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'The company or organization where you do your internship.',
                              style: TextStyle(fontSize: 12, color: _mute),
                            ),
                            const SizedBox(height: 14),
                            const _FieldLabel('Organization address'),
                            const SizedBox(height: 6),
                            TextField(
                              key: const Key('uni-org-address'),
                              controller: _orgAddressController,
                              maxLines: 3,
                              minLines: 2,
                              decoration: _fieldDecoration(
                                hintText:
                                    'e.g. Level 5, Menara ABC, Cyberjaya, Selangor',
                              ),
                            ),
                            const SizedBox(height: 14),
                            const _FieldLabel('Department'),
                            const SizedBox(height: 6),
                            TextField(
                              key: const Key('uni-department'),
                              controller: _departmentController,
                              decoration: _fieldDecoration(
                                hintText: 'e.g. IT Department',
                              ),
                            ),
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      key: const Key('uni-save-export'),
                      onPressed: (_loading || _submitting)
                          ? null
                          : _saveAndExport,
                      style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 19),
                      label: Text(
                        _submitting ? 'Exporting PDF...' : 'Save & Export PDF',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: _ink,
    ),
  );
}

class _SegmentBtn extends StatelessWidget {
  const _SegmentBtn({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? Colors.white : Colors.transparent,
    borderRadius: BorderRadius.circular(999),
    elevation: selected ? 1 : 0,
    shadowColor: Colors.black.withValues(alpha: 0.08),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: selected ? _ink : _mute,
          ),
        ),
      ),
    ),
  );
}
