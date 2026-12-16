import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'data/mobile_api.dart';
import 'services/chat_media_cache.dart';
import 'widgets/app_feedback_snackbar.dart';

const _pBg = Color(0xFFF7F7FA);
const _pInk = Color(0xFF1C1C1E);
const _pMute = Color(0xFF636366);
const _pLine = Color(0xFFE5E5EA);
const _pBlue = Color(0xFF0058BC);
const _pBlueSoft = Color(0xFFEBF2FF);
const _pGreen = Color(0xFF006E28);
const _pRed = Color(0xFFBA1A1A);

enum _ProfileSection { profile, company, memories }

enum _MemoryFilter { all, logbook, calendar, chat }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.api,
    required this.student,
    required this.onLogout,
    this.onStudentUpdated,
    this.pickImageOverride,
    super.key,
  });

  final MobileApi api;
  final JsonMap student;
  final Future<void> Function() onLogout;
  final ValueChanged<JsonMap>? onStudentUpdated;
  final Future<XFile?> Function(ImageSource source)? pickImageOverride;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  _ProfileSection _activeTab = _ProfileSection.profile;
  _MemoryFilter _memoryFilter = _MemoryFilter.all;
  late JsonMap _student = Map<String, dynamic>.from(widget.student);
  JsonMap _stats = const {'entries': 0, 'photos': 0, 'weeks': 0};
  List<JsonMap> _memories = const [];
  bool _loading = true;
  bool _uploadingAvatar = false;
  bool _uploadingCover = false;
  String? _loadError;
  Uint8List? _localAvatarBytes;
  Uint8List? _localCoverBytes;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final response = await widget.api.profile();
      if (!mounted) return;
      final rawStudent = response['student'];
      final rawStats = response['stats'];
      final rawMemories = response['memories'];
      setState(() {
        if (rawStudent is Map) {
          _student = Map<String, dynamic>.from(rawStudent);
          widget.onStudentUpdated?.call(_student);
        }
        if (rawStats is Map) {
          _stats = Map<String, dynamic>.from(rawStats);
        }
        if (rawMemories is List) {
          _memories = rawMemories
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
        _loading = false;
        _loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = friendlyErrorMessage(
          error,
          fallback: 'Could not refresh profile data.',
        );
      });
    }
  }

  Future<void> _openMediaSheet({String? directTarget}) async {
    if (_uploadingAvatar || _uploadingCover) return;
    final target =
        directTarget ??
        await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          backgroundColor: Colors.white,
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(
                  title: Text(
                    'Update profile visuals',
                    style: TextStyle(
                      fontFamily: 'Jost',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _pInk,
                    ),
                  ),
                ),
                ListTile(
                  key: const Key('profile-choose-avatar'),
                  leading: const Icon(
                    Icons.account_circle_outlined,
                    color: _pBlue,
                  ),
                  title: const Text('Change profile photo'),
                  subtitle: const Text('Square avatar shown across your profile'),
                  onTap: () => Navigator.pop(context, 'avatar'),
                ),
                ListTile(
                  key: const Key('profile-choose-cover'),
                  leading: const Icon(
                    Icons.wallpaper_outlined,
                    color: _pGreen,
                  ),
                  title: const Text('Change background cover'),
                  subtitle: const Text('Banner behind your profile header'),
                  onTap: () => Navigator.pop(context, 'cover'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
    if (target == null || !mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const Key('profile-media-gallery'),
              leading: const Icon(Icons.photo_library_outlined, color: _pBlue),
              title: const Text('Choose from Photo Library'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              key: const Key('profile-media-camera'),
              leading: const Icon(Icons.photo_camera_outlined, color: _pGreen),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _uploadMedia(target: target, source: source);
  }

  Future<void> _uploadMedia({
    required String target,
    required ImageSource source,
  }) async {
    final previousAvatar = _localAvatarBytes;
    final previousCover = _localCoverBytes;
    try {
      final picker = widget.pickImageOverride;
      final picked = picker != null
          ? await picker(source)
          : await ImagePicker().pickImage(source: source, imageQuality: 85);
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 10 * 1024 * 1024) {
        showAppFeedbackSnackBar(
          context,
          message: 'Photo must be 10 MB or smaller.',
          tone: AppFeedbackTone.warning,
        );
        return;
      }

      final isAvatar = target == 'avatar';
      setState(() {
        if (isAvatar) {
          _uploadingAvatar = true;
          _localAvatarBytes = bytes;
        } else {
          _uploadingCover = true;
          _localCoverBytes = bytes;
        }
      });

      final upload = MobileUpload(name: picked.name, bytes: bytes);
      final response = await widget.api.updateProfileMedia(
        avatar: isAvatar ? upload : null,
        cover: isAvatar ? null : upload,
      );
      if (!mounted) return;

      final returnedAvatar = response['profile_photo_url'] as String?;
      final returnedCover = response['cover_photo_url'] as String?;
      if (isAvatar && (returnedAvatar ?? '').trim().isNotEmpty) {
        unawaited(
          ChatMediaCache.put(_resolveUrl(returnedAvatar!), bytes),
        );
      }
      if (!isAvatar && (returnedCover ?? '').trim().isNotEmpty) {
        unawaited(
          ChatMediaCache.put(_resolveUrl(returnedCover!), bytes),
        );
      }

      setState(() {
        if (response['student'] is Map) {
          _student = Map<String, dynamic>.from(response['student'] as Map);
        } else {
          if (returnedAvatar != null) {
            _student['profile_photo_url'] = returnedAvatar;
          }
          if (returnedCover != null) {
            _student['cover_photo_url'] = returnedCover;
          }
        }
        _uploadingAvatar = false;
        _uploadingCover = false;
      });
      widget.onStudentUpdated?.call(_student);
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.success,
          title: 'Photo Updated',
          message: isAvatar
              ? 'Your profile photo has been updated.'
              : 'Your cover photo has been updated.',
          autoDismiss: true,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _localAvatarBytes = previousAvatar;
        _localCoverBytes = previousCover;
        _uploadingAvatar = false;
        _uploadingCover = false;
      });
      await showAppStatusDialog(
        context,
        tone: AppStatusTone.error,
        title: 'Photo Not Updated',
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not update photo. Please try again.',
        ),
      );
    }
  }

  String _resolveUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed);
    final base = Uri.tryParse(widget.api.serverUrl);
    if ((parsed != null && parsed.hasAuthority) || base == null) {
      return trimmed;
    }
    return base.resolve(trimmed).toString();
  }

  String _displayValue(dynamic raw, {String fallback = 'Not set'}) {
    final str = raw?.toString().trim() ?? '';
    return str.isEmpty ? fallback : str;
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final name = _displayValue(_student['name'], fallback: 'Student');
    final initial = name.isEmpty ? 'S' : name[0].toUpperCase();
    final course = _student['course']?.toString().trim() ?? '';
    final matric = _student['matric_no']?.toString().trim() ?? '';
    final subtitleParts = [
      if (course.isNotEmpty) course,
      if (matric.isNotEmpty) matric,
    ];
    final subtitle = subtitleParts.isNotEmpty
        ? subtitleParts.join(' · ')
        : 'Student';
    final avatarUrl = _student['profile_photo_url'] as String?;
    final coverUrl = _student['cover_photo_url'] as String?;

    final entriesCount = (_stats['entries'] as num?)?.toInt() ?? 0;
    final photosCount = _memories.isNotEmpty
        ? _memories.length
        : (_stats['photos'] as num?)?.toInt() ?? 0;
    final weeksCount =
        (_stats['weeks'] as num?)?.toInt() ??
        (_student['internship_weeks'] as num?)?.toInt() ??
        0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('student-profile-screen'),
        backgroundColor: Colors.white,
        body: RefreshIndicator(
          onRefresh: _loadProfile,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    _buildCoverAndAvatarHeader(
                      topInset: topInset,
                      initial: initial,
                      avatarUrl: avatarUrl,
                      coverUrl: coverUrl,
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Jost',
                              color: _pInk,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: _pMute,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: _StatColumn(
                              value: '$entriesCount',
                              label: 'Entries',
                            ),
                          ),
                          Container(width: 1, height: 28, color: _pLine),
                          Expanded(
                            child: _StatColumn(
                              value: '$photosCount',
                              label: 'Photos',
                            ),
                          ),
                          Container(width: 1, height: 28, color: _pLine),
                          Expanded(
                            child: _StatColumn(
                              value: weeksCount > 0 ? '$weeksCount' : '—',
                              label: 'Weeks',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              key: const Key('profile-edit-photos-btn'),
                              onPressed: (_uploadingAvatar || _uploadingCover)
                                  ? null
                                  : () => _openMediaSheet(),
                              icon: const Icon(
                                Icons.photo_camera_outlined,
                                size: 17,
                              ),
                              label: const Text(
                                'Edit photos',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: _pBlue,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                minimumSize: const Size(0, 44),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              key: const Key('profile-logout-btn'),
                              onPressed: () async {
                                Navigator.of(context).pop();
                                await widget.onLogout();
                              },
                              icon: const Icon(
                                Icons.logout_rounded,
                                size: 17,
                                color: _pRed,
                              ),
                              label: const Text(
                                'Log out',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: _pRed),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFF7F7FA),
                                foregroundColor: _pRed,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                minimumSize: const Size(0, 44),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          backgroundColor: _pLine,
                          color: _pBlue,
                        ),
                      )
                    else if (_loadError != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFF5D3A8),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Showing cached profile data. Pull down to refresh.',
                                  style: TextStyle(
                                    color: Color(0xFF9E4700),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadProfile,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    _buildTabBar(),
                  ],
                ),
              ),
              if (_activeTab == _ProfileSection.profile)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 28),
                  sliver: SliverList.list(children: _buildProfileDetails()),
                )
              else if (_activeTab == _ProfileSection.company)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 28),
                  sliver: SliverList.list(children: _buildCompanyDetails()),
                )
              else
                ..._buildMemoriesSlivers(bottomInset),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCoverAndAvatarHeader({
    required double topInset,
    required String initial,
    required String? avatarUrl,
    required String? coverUrl,
  }) {
    const coverHeight = 165.0;
    const avatarRadius = 46.0;
    final totalCover = topInset + coverHeight;

    return SizedBox(
      height: totalCover + avatarRadius + 4,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: totalCover,
            child: GestureDetector(
              onTap: () => _openMediaSheet(directTarget: 'cover'),
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_localCoverBytes != null)
                      Image.memory(
                        _localCoverBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    else if ((coverUrl ?? '').trim().isNotEmpty)
                      _CachedRemoteImage(
                        url: _resolveUrl(coverUrl!),
                        fetchBytes: widget.api.attachmentBytes,
                        fit: BoxFit.cover,
                        fallback: const _DefaultCoverGradient(),
                      )
                    else
                      const _DefaultCoverGradient(),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.28),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.16),
                          ],
                        ),
                      ),
                    ),
                    if (_uploadingCover)
                      Container(
                        color: Colors.black.withValues(alpha: 0.25),
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Rounded white sheet shoulder matching the reference curved profile card
          Positioned(
            top: totalCover - 18,
            left: 0,
            right: 0,
            height: 22,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
            ),
          ),
          Positioned(
            top: topInset + 10,
            left: 14,
            child: Material(
              color: Colors.white.withValues(alpha: 0.92),
              shape: const CircleBorder(),
              elevation: 2,
              child: InkWell(
                key: const Key('profile-back'),
                customBorder: const CircleBorder(),
                onTap: () => Navigator.of(context).pop(),
                child: const SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.chevron_left_rounded,
                    color: _pInk,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: topInset + 10,
            right: 14,
            child: Material(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                key: const Key('profile-edit-cover'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => _openMediaSheet(directTarget: 'cover'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.photo_camera_outlined,
                        color: Colors.white,
                        size: 14,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Edit cover',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: GestureDetector(
                key: const Key('profile-edit-avatar'),
                onTap: () => _openMediaSheet(directTarget: 'avatar'),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: avatarRadius * 2,
                      height: avatarRadius * 2,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_localAvatarBytes != null)
                              Image.memory(
                                _localAvatarBytes!,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              )
                            else if ((avatarUrl ?? '').trim().isNotEmpty)
                              _CachedRemoteImage(
                                url: _resolveUrl(avatarUrl!),
                                fetchBytes: widget.api.attachmentBytes,
                                fit: BoxFit.cover,
                                fallback: _DefaultAvatarBadge(initial: initial),
                              )
                            else
                              _DefaultAvatarBadge(initial: initial),
                            if (_uploadingAvatar)
                              Container(
                                color: Colors.black.withValues(alpha: 0.35),
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: _pBlue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar() {
    Widget tab({
      required Key key,
      required String label,
      required IconData icon,
      required _ProfileSection section,
    }) {
      final selected = _activeTab == section;
      return Expanded(
        child: InkWell(
          key: key,
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _activeTab = section);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: selected ? _pInk : _pLine,
                  width: selected ? 2.2 : 1,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: selected ? _pInk : _pMute,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? _pInk : _pMute,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab(
          key: const Key('profile-tab-profile'),
          label: 'Profile',
          icon: Icons.person_outline_rounded,
          section: _ProfileSection.profile,
        ),
        tab(
          key: const Key('profile-tab-company'),
          label: 'Company',
          icon: Icons.apartment_rounded,
          section: _ProfileSection.company,
        ),
        tab(
          key: const Key('profile-tab-memories'),
          label: 'Memories',
          icon: Icons.photo_library_outlined,
          section: _ProfileSection.memories,
        ),
      ],
    );
  }

  List<Widget> _buildProfileDetails() {
    final lecturerFaculty = _student['lecturer_faculty']?.toString().trim() ?? '';
    final lecturerEmail = _student['lecturer_email']?.toString().trim() ?? '';
    final lecturerExtra = [
      if (lecturerFaculty.isNotEmpty) lecturerFaculty,
      if (lecturerEmail.isNotEmpty) lecturerEmail,
    ].join(' · ');

    return [
      _DetailCard(
        title: 'Personal & registration',
        icon: Icons.badge_outlined,
        rows: [
          _DetailRowData('Full name', _displayValue(_student['name'])),
          _DetailRowData('Matric number', _displayValue(_student['matric_no'])),
          _DetailRowData('Email address', _displayValue(_student['email'])),
          _DetailRowData('Phone number', _displayValue(_student['phone_no'])),
        ],
      ),
      const SizedBox(height: 14),
      _DetailCard(
        title: 'Academic & faculty',
        icon: Icons.school_outlined,
        rows: [
          _DetailRowData('Course', _displayValue(_student['course'])),
          _DetailRowData('University', _displayValue(_student['university'])),
          _DetailRowData(
            'Faculty evaluator',
            _displayValue(_student['lecturer'], fallback: 'Not assigned'),
            subtitle: lecturerExtra.isNotEmpty ? lecturerExtra : null,
          ),
        ],
      ),
      const SizedBox(height: 14),
      _DetailCard(
        title: 'Internship schedule',
        icon: Icons.calendar_today_outlined,
        rows: [
          _DetailRowData(
            'Start date',
            _displayValue(_student['internship_start']),
          ),
          _DetailRowData(
            'Duration',
            (_student['internship_weeks'] as num?) != null
                ? '${_student['internship_weeks']} weeks'
                : 'Not set',
          ),
          _DetailRowData(
            'Working days',
            _displayValue(_student['working_days'], fallback: 'Mon to Fri'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildCompanyDetails() {
    final companyRaw = _student['company'];
    final company = companyRaw is Map
        ? Map<String, dynamic>.from(companyRaw)
        : const <String, dynamic>{};
    final svoRaw = _student['industry_supervisor'];
    final svo = svoRaw is Map
        ? Map<String, dynamic>.from(svoRaw)
        : const <String, dynamic>{};

    return [
      _DetailCard(
        title: 'Internship workplace',
        icon: Icons.business_center_outlined,
        rows: [
          _DetailRowData(
            'Organisation Name',
            _displayValue(company['name'] ?? _student['company_name']),
          ),
          _DetailRowData('Department', _displayValue(company['department'])),
          _DetailRowData(
            'Workplace address',
            _displayValue(
              company['address'] ?? _student['organization_address'],
            ),
          ),
          _DetailRowData(
            'Office contact number',
            _displayValue(company['phone'] ?? _student['company_phone']),
          ),
          _DetailRowData(
            'Workplace email',
            _displayValue(company['email'] ?? _student['company_email']),
          ),
        ],
      ),
      const SizedBox(height: 14),
      _DetailCard(
        title: 'Industry supervisor',
        icon: Icons.supervisor_account_outlined,
        rows: [
          _DetailRowData(
            "Supervisor's full name",
            _displayValue(
              svo['name'] ??
                  _student['company_supervisor_name'] ??
                  _student['supervisor'],
              fallback: 'Not assigned',
            ),
          ),
          _DetailRowData(
            'Position',
            _displayValue(
              svo['position'] ?? _student['company_supervisor_position'],
            ),
          ),
          _DetailRowData(
            'Direct mobile / ext.',
            _displayValue(svo['phone'] ?? _student['company_supervisor_phone']),
          ),
          _DetailRowData(
            'Work email',
            _displayValue(svo['email'] ?? _student['company_supervisor_email']),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildMemoriesSlivers(double bottomInset) {
    final logbookCount =
        _memories.where((m) => m['source'] == 'logbook').length;
    final calendarCount =
        _memories.where((m) => m['source'] == 'calendar').length;
    final chatCount = _memories.where((m) => m['source'] == 'chat').length;

    final filtered = switch (_memoryFilter) {
      _MemoryFilter.all => _memories,
      _MemoryFilter.logbook =>
        _memories.where((m) => m['source'] == 'logbook').toList(),
      _MemoryFilter.calendar =>
        _memories.where((m) => m['source'] == 'calendar').toList(),
      _MemoryFilter.chat =>
        _memories.where((m) => m['source'] == 'chat').toList(),
    };

    return [
      SliverToBoxAdapter(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: Row(
            children: [
              _FilterChipPill(
                label: 'All (${_memories.length})',
                selected: _memoryFilter == _MemoryFilter.all,
                onTap: () => setState(() => _memoryFilter = _MemoryFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterChipPill(
                label: 'Logbook ($logbookCount)',
                selected: _memoryFilter == _MemoryFilter.logbook,
                onTap: () =>
                    setState(() => _memoryFilter = _MemoryFilter.logbook),
              ),
              const SizedBox(width: 8),
              _FilterChipPill(
                label: 'Calendar ($calendarCount)',
                selected: _memoryFilter == _MemoryFilter.calendar,
                onTap: () =>
                    setState(() => _memoryFilter = _MemoryFilter.calendar),
              ),
              const SizedBox(width: 8),
              _FilterChipPill(
                label: 'Chat ($chatCount)',
                selected: _memoryFilter == _MemoryFilter.chat,
                onTap: () => setState(() => _memoryFilter = _MemoryFilter.chat),
              ),
            ],
          ),
        ),
      ),
      if (filtered.isEmpty)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 24, 20, bottomInset + 32),
          sliver: SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _pBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _pLine),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.photo_library_outlined,
                    size: 32,
                    color: _pMute,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No photos uploaded yet',
                    style: TextStyle(
                      color: _pInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Photos you upload or capture in Logbook, Calendar notes, or Messages will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _pMute, fontSize: 12.5, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, bottomInset + 28),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.82,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final item = filtered[index];
              final url = _resolveUrl(item['url'] as String? ?? '');
              final label = item['label'] as String? ?? '';
              return RepaintBoundary(
                key: ValueKey('memory-${item['id'] ?? index}'),
                child: GestureDetector(
                  onTap: () => _openMemoryLightbox(filtered, index),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _CachedRemoteImage(
                          url: url,
                          fetchBytes: widget.api.attachmentBytes,
                          fit: BoxFit.cover,
                          cacheWidthHint: 280,
                          fallback: Container(
                            color: _pBg,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.image_outlined,
                              color: _pMute,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(7, 16, 7, 6),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.65),
                                ],
                              ),
                            ),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }, childCount: filtered.length),
          ),
        ),
    ];
  }

  void _openMemoryLightbox(List<JsonMap> items, int initialIndex) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _MemoriesLightbox(
          items: items,
          initialIndex: initialIndex,
          resolveUrl: _resolveUrl,
          fetchBytes: widget.api.attachmentBytes,
        ),
      ),
    );
  }
}

class _DefaultCoverGradient extends StatelessWidget {
  const _DefaultCoverGradient();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1E3A8A), Color(0xFF2B52D8), Color(0xFF5B7CFF)],
      ),
    ),
  );
}

class _DefaultAvatarBadge extends StatelessWidget {
  const _DefaultAvatarBadge({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) => Container(
    color: _pBlue,
    alignment: Alignment.center,
    child: Text(
      initial,
      style: const TextStyle(
        fontFamily: 'Jost',
        color: Colors.white,
        fontSize: 32,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          fontFamily: 'Jost',
          color: _pInk,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        label,
        style: const TextStyle(
          color: _pMute,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}

class _DetailRowData {
  const _DetailRowData(this.label, this.value, {this.subtitle});

  final String label;
  final String value;
  final String? subtitle;
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({
    required this.title,
    required this.icon,
    required this.rows,
  });

  final String title;
  final IconData icon;
  final List<_DetailRowData> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _pLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: _pBlueSoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 16, color: _pBlue),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _pInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _pLine),
          for (var i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rows[i].label,
                    style: const TextStyle(
                      color: _pMute,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    rows[i].value,
                    style: TextStyle(
                      color: rows[i].value == 'Not set' ||
                              rows[i].value == 'Not assigned'
                          ? _pMute
                          : _pInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  if (rows[i].subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      rows[i].subtitle!,
                      style: const TextStyle(color: _pMute, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            if (i < rows.length - 1)
              const Divider(height: 1, indent: 16, endIndent: 16, color: _pLine),
          ],
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _pBlue : _pBg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected ? null : Border.all(color: _pLine),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _pInk,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _CachedRemoteImage extends StatefulWidget {
  const _CachedRemoteImage({
    required this.url,
    required this.fetchBytes,
    required this.fit,
    required this.fallback,
    this.cacheWidthHint = 640,
  });

  final String url;
  final Future<Uint8List> Function(String url) fetchBytes;
  final BoxFit fit;
  final Widget fallback;
  final int cacheWidthHint;

  @override
  State<_CachedRemoteImage> createState() => _CachedRemoteImageState();
}

class _CachedRemoteImageState extends State<_CachedRemoteImage> {
  Uint8List? _bytes;
  bool _failed = false;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _CachedRemoteImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  void _load() {
    final url = widget.url.trim();
    if (url.isEmpty) {
      _bytes = null;
      _failed = true;
      return;
    }
    final cached = ChatMediaCache.peek(url);
    if (cached != null) {
      _bytes = cached;
      _failed = false;
      return;
    }
    _bytes = null;
    _failed = false;
    final token = ++_token;
    ChatMediaCache.getOrFetch(url, widget.fetchBytes).then((data) {
      if (!mounted || token != _token) return;
      setState(() {
        if (data != null && data.isNotEmpty) {
          _bytes = data;
          _failed = false;
        } else {
          _failed = true;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      final decodeWidth =
          (MediaQuery.devicePixelRatioOf(context) * widget.cacheWidthHint)
              .round()
              .clamp(240, 1400);
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => widget.fallback,
      );
    }
    if (_failed) return widget.fallback;
    return Container(
      color: _pBg,
      alignment: Alignment.center,
      child: const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
}

class _MemoriesLightbox extends StatefulWidget {
  const _MemoriesLightbox({
    required this.items,
    required this.initialIndex,
    required this.resolveUrl,
    required this.fetchBytes,
  });

  final List<JsonMap> items;
  final int initialIndex;
  final String Function(String raw) resolveUrl;
  final Future<Uint8List> Function(String url) fetchBytes;

  @override
  State<_MemoriesLightbox> createState() => _MemoriesLightboxState();
}

class _MemoriesLightboxState extends State<_MemoriesLightbox> {
  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex,
  );
  late int _currentIndex = widget.initialIndex;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.items[_currentIndex];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              current['label'] as String? ?? 'Memory',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            if ((current['title'] as String? ?? '').isNotEmpty)
              Text(
                current['title'] as String,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
          ],
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_currentIndex + 1} / ${widget.items.length}',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.items.length,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final url = widget.resolveUrl(item['url'] as String? ?? '');
          return InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: Center(
              child: _CachedRemoteImage(
                url: url,
                fetchBytes: widget.fetchBytes,
                fit: BoxFit.contain,
                cacheWidthHint: 1080,
                fallback: const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white70,
                  size: 40,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
