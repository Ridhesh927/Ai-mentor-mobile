import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/stitch_widgets.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../../../l10n/safe_localizations.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/community_models.dart';
import '../providers/community_provider.dart';

/// Runs a community mutation and shows a SnackBar if it fails.
Future<void> _runMutation(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Something went wrong. Please try again.')),
    );
  }
}

class PostThreadScreen extends ConsumerStatefulWidget {
  const PostThreadScreen({super.key, required this.initialPost});

  final CommunityPost initialPost;

  @override
  ConsumerState<PostThreadScreen> createState() => _PostThreadScreenState();
}

class _PostThreadScreenState extends ConsumerState<PostThreadScreen> {
  late CommunityPost _post;
  final _replyController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _post = widget.initialPost;
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _sendReply() async {
    final text = _replyController.text.trim();
    if (text.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final updated = await ref
          .read(communityRepositoryProvider)
          .addReply(postId: _post.id, text: text);
      if (!mounted) return;
      _replyController.clear();
      setState(() {
        _post = updated;
        _isSubmitting = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _openReportSheet({String? replyId}) async {
    final reasonController = TextEditingController(
      text: 'Inappropriate content',
    );
    final descController = TextEditingController();

    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Material3SheetScaffold(
        title: 'Report Content',
        subtitle: 'Tell us why this content violates community guidelines',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: reasonController,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: descController,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        footer: Material3SheetFooter(
          cancelLabel: 'Cancel',
          onCancel: () => Navigator.pop(sheetCtx),
          confirmLabel: 'Submit Report',
          onConfirm: () async {
            final reason = reasonController.text.trim();
            if (reason.isEmpty) return;
            Navigator.pop(sheetCtx);
            try {
              await ref
                  .read(communityRepositoryProvider)
                  .reportContent(
                    postId: _post.id,
                    replyId: replyId,
                    reason: reason,
                    description: descController.text,
                  );
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Report submitted for review.')),
              );
            } on ApiException catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
    reasonController.dispose();
    descController.dispose();
  }

  Future<void> _editReplySheet(CommunityReply reply) async {
    final controller = TextEditingController(text: reply.text);
    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Material3SheetScaffold(
        title: 'Edit Reply',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: TextField(
            controller: controller,
            maxLines: 3,
            maxLength: ValidationRules.maxReplyLength,
            decoration: const InputDecoration(
              labelText: 'Reply',
              alignLabelWithHint: true,
            ),
          ),
        ),
        footer: Material3SheetFooter(
          cancelLabel: 'Cancel',
          onCancel: () => Navigator.pop(sheetCtx),
          confirmLabel: 'Save Reply',
          onConfirm: () async {
            final text = controller.text.trim();
            if (text.isEmpty) return;
            Navigator.pop(sheetCtx);
            try {
              final updated = await ref
                  .read(communityRepositoryProvider)
                  .editReply(postId: _post.id, replyId: reply.id, text: text);
              if (mounted) setState(() => _post = updated);
            } on ApiException catch (e) {
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(e.message)));
            }
          },
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _openReplyActionsSheet(
    CommunityReply reply, {
    required bool isMine,
  }) async {
    final colors = context.appColors;
    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Material3SheetScaffold(
        title: 'Reply Options',
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isMine) ...[
                Material3ActionCard(
                  icon: LucideIcons.pencil,
                  title: 'Edit Reply',
                  accentColor: colors.actionBlue,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    _editReplySheet(reply);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                Material3ActionCard(
                  icon: LucideIcons.trash2,
                  title: 'Delete Reply',
                  accentColor: colors.error,
                  onTap: () async {
                    Navigator.pop(sheetCtx);

                    await _runMutation(context, () async {
                      await ref
                          .read(communityRepositoryProvider)
                          .deleteReply(postId: _post.id, replyId: reply.id);
                      if (!mounted) return;
                      setState(() {
                        _post = CommunityPost(
                          id: _post.id,
                          type: _post.type,
                          courseId: _post.courseId,
                          courseName: _post.courseName,
                          category: _post.category,
                          content: _post.content,
                          authorId: _post.authorId,
                          authorName: _post.authorName,
                          authorAvatarUrl: _post.authorAvatarUrl,
                          likes: _post.likes,
                          dislikes: _post.dislikes,
                          replies: _post.replies
                              .where((r) => r.id != reply.id)
                              .toList(),
                          createdAt: _post.createdAt,
                        );
                      });
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Material3ActionCard(
                icon: LucideIcons.flag,
                title: 'Report Reply',
                accentColor: colors.warning,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _openReportSheet(replyId: reply.id);
                },
              ),
            ],
          ),
        ),
        footer: Material3SheetFooter(
          singleActionLabel: 'Cancel',
          onSingleAction: () => Navigator.pop(sheetCtx),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(authProvider).user?.id ?? '';
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Discussion Thread'),
        actions: [
          IconButton(
            tooltip: 'Report post',
            onPressed: () => _openReportSheet(),
            icon: const Icon(LucideIcons.flag, size: 18),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AppAvatar(
                                name: _post.authorName,
                                imageUrl: _post.authorAvatarUrl,
                                radius: 18,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _post.authorName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    if (_post.createdAt != null)
                                      Text(
                                        DateFormat.yMMMd().add_jm().format(
                                          _post.createdAt!,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            _post.content,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              ActionChip(
                                avatar: Icon(
                                  LucideIcons.thumbsUp,
                                  size: 16,
                                  color: _post.likes.contains(currentUserId)
                                      ? colors.brandTeal
                                      : null,
                                ),
                                label: Text('${_post.likes.length}'),
                                onPressed: () =>
                                    _runMutation(context, () async {
                                      final updated = await ref
                                          .read(communityRepositoryProvider)
                                          .toggleLike(_post.id);
                                      if (mounted) {
                                        setState(() => _post = updated);
                                      }
                                    }),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              ActionChip(
                                avatar: Icon(
                                  LucideIcons.thumbsDown,
                                  size: 16,
                                  color: _post.dislikes.contains(currentUserId)
                                      ? colors.error
                                      : null,
                                ),
                                label: Text('${_post.dislikes.length}'),
                                onPressed: () =>
                                    _runMutation(context, () async {
                                      final updated = await ref
                                          .read(communityRepositoryProvider)
                                          .toggleDislike(_post.id);
                                      if (mounted)
                                        setState(() => _post = updated);
                                    }),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Replies (${_post.replies.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_post.replies.isEmpty)
                    Text(
                      'No replies yet. Join the conversation below.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colors.textMuted),
                    )
                  else
                    ..._post.replies.map((reply) {
                      final isMine = reply.userId == currentUserId;
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: ListTile(
                          leading: AppAvatar(
                            name: reply.userName,
                            imageUrl: reply.avatarUrl,
                            radius: 16,
                          ),
                          title: Text(reply.userName),
                          subtitle: Text(reply.text),
                          trailing: IconButton(
                            tooltip: 'Reply options',
                            onPressed: () =>
                                _openReplyActionsSheet(reply, isMine: isMine),
                            icon: const Icon(
                              LucideIcons.ellipsisVertical,
                              size: 18,
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: colors.cardSurface,
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _replyController,
                      maxLength: ValidationRules.maxReplyLength,
                      decoration: const InputDecoration(
                        hintText: 'Write a reply...',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    height: 48,
                    width: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: _isSubmitting ? null : _sendReply,
                      child: const Icon(LucideIcons.sendHorizontal, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});

  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  String _tab = 'global';
  String _category = 'All Categories';
  String _sort = 'latest';
  CourseRoomStat? _selectedCourseRoom;

  static const List<String> _globalCategories = [
    'All Categories',
    'General',
    'Study Tips',
    'Projects',
    'Career',
  ];

  Future<void> _openSortSheet() async {
    final l10n = context.l10n;
    final chosen = await showMaterial3PickerBottomSheet<String>(
      context: context,
      title: l10n.sortDiscussions,
      subtitle: l10n.sortDiscussionsSubtitle,
      initialValue: _sort,
      cancelLabel: l10n.cancel,
      applyLabel: l10n.apply,
      options: [
        Material3SheetOption(
          value: 'latest',
          label: l10n.sortLatest,
          icon: LucideIcons.clock,
        ),
        Material3SheetOption(
          value: 'popular',
          label: l10n.sortPopular,
          icon: LucideIcons.flame,
        ),
      ],
    );
    if (chosen != null && chosen != _sort && mounted) {
      setState(() => _sort = chosen);
    }
  }

  Future<void> _openComposeSheet() async {
    final contentController = TextEditingController();
    var category = 'General';
    final isCourseTab = _tab == 'courses' && _selectedCourseRoom != null;

    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Material3SheetScaffold(
          title: isCourseTab
              ? 'Post in ${_selectedCourseRoom!.courseName}'
              : 'New Global Discussion',
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isCourseTab) ...[
                  BottomSheetPickerField<String>(
                    label: 'Category',
                    value: category,
                    options: _globalCategories
                        .where((c) => c != 'All Categories')
                        .map((c) => SheetPickerOption(value: c, label: c))
                        .toList(),
                    onChanged: (v) => setSheetState(() => category = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextField(
                  controller: contentController,
                  maxLines: 4,
                  maxLength: ValidationRules.maxPostLength,
                  decoration: const InputDecoration(
                    labelText: 'Your message',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
          footer: Material3SheetFooter(
            cancelLabel: context.l10n.cancel,
            onCancel: () => Navigator.pop(sheetCtx),
            confirmLabel: context.l10n.publishPost,
            onConfirm: () async {
              final text = contentController.text.trim();
              if (text.isEmpty) return;
              Navigator.pop(sheetCtx);
              try {
                await ref
                    .read(communityRepositoryProvider)
                    .createPost(
                      type: isCourseTab ? 'course' : 'global',
                      content: text,
                      category: category,
                      courseId: _selectedCourseRoom?.courseId,
                      courseName: _selectedCourseRoom?.courseName,
                    );
                if (isCourseTab) {
                  ref.invalidate(
                    coursePostsProvider((
                      courseId: _selectedCourseRoom!.courseId,
                      sort: _sort,
                    )),
                  );
                } else {
                  ref.invalidate(
                    globalPostsProvider((category: _category, sort: _sort)),
                  );
                }
              } on ApiException catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ),
      ),
    );
    contentController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(authProvider).user?.id ?? '';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: (_tab == 'courses' && _selectedCourseRoom != null)
            ? 0
            : AppSpacing.lg,
        title: Text(
          _tab == 'courses' && _selectedCourseRoom != null
              ? _selectedCourseRoom!.courseName
              : context.l10n.communityTitle,
        ),
        leading: (_tab == 'courses' && _selectedCourseRoom != null)
            ? IconButton(
                onPressed: () => setState(() => _selectedCourseRoom = null),
                icon: const Icon(LucideIcons.arrowLeft),
              )
            : null,
        actions: [
          IconButton(
            tooltip: 'Sort posts',
            onPressed: _openSortSheet,
            icon: const Icon(LucideIcons.arrowUpDown, size: 20),
          ),
        ],
      ),
      floatingActionButton: (_tab == 'global' || _selectedCourseRoom != null)
          ? FloatingActionButton.extended(
              onPressed: _openComposeSheet,
              icon: const Icon(LucideIcons.plus, size: 18),
              label: Text(context.l10n.postButton),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'global',
                    label: Text('Global'),
                    icon: Icon(LucideIcons.globe, size: 16),
                  ),
                  ButtonSegment(
                    value: 'courses',
                    label: Text('Course Rooms'),
                    icon: Icon(LucideIcons.bookOpen, size: 16),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() {
                  _tab = s.first;
                  _selectedCourseRoom = null;
                }),
              ),
            ),
            if (_tab == 'global')
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  itemCount: _globalCategories.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (_, idx) {
                    final cat = _globalCategories[idx];
                    return ChoiceChip(
                      label: Text(cat),
                      selected: _category == cat,
                      onSelected: (_) => setState(() => _category = cat),
                    );
                  },
                ),
              ),
            Expanded(
              child: _tab == 'global'
                  ? _buildPostsList(
                      ref.watch(
                        globalPostsProvider((category: _category, sort: _sort)),
                      ),
                      currentUserId,
                      () => ref.invalidate(
                        globalPostsProvider((category: _category, sort: _sort)),
                      ),
                    )
                  : (_selectedCourseRoom == null
                        ? _buildCourseRoomsList()
                        : _buildPostsList(
                            ref.watch(
                              coursePostsProvider((
                                courseId: _selectedCourseRoom!.courseId,
                                sort: _sort,
                              )),
                            ),
                            currentUserId,
                            () => ref.invalidate(
                              coursePostsProvider((
                                courseId: _selectedCourseRoom!.courseId,
                                sort: _sort,
                              )),
                            ),
                          )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCourseRoomsList() {
    final roomsAsync = ref.watch(courseRoomsProvider);
    return roomsAsync.when(
      loading: () => const SkeletonCardList(itemCount: 4, cardHeight: 80),
      error: (err, _) => ErrorRetryView(
        message: err.toString(),
        onRetry: () => ref.invalidate(courseRoomsProvider),
      ),
      data: (rooms) {
        if (rooms.isEmpty) {
          return const EmptyStateView(
            icon: LucideIcons.messagesSquare,
            title: 'No course discussions yet',
            subtitle:
                'Enroll in a course or start a conversation in the Global tab.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(courseRoomsProvider);
            await ref.read(courseRoomsProvider.future);
          },
          child: ListView.separated(
            padding: ScreenInsets.tabListPadding(context),
            itemCount: rooms.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, idx) {
              final room = rooms[idx];
              return Card(
                child: ListTile(
                  leading: Icon(
                    room.isEnrolled
                        ? LucideIcons.messageSquare
                        : LucideIcons.lock,
                    color: room.isEnrolled
                        ? context.appColors.brandTeal
                        : context.appColors.textMuted,
                  ),
                  title: Text(room.courseName),
                  subtitle: Text('${room.postCount} discussion(s)'),
                  trailing: Chip(
                    label: Text(room.isEnrolled ? 'Joined' : 'Locked'),
                  ),
                  onTap: () => setState(() => _selectedCourseRoom = room),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildPostsList(
    AsyncValue<List<CommunityPost>> postsAsync,
    String currentUserId,
    VoidCallback onInvalidate,
  ) {
    return postsAsync.when(
      loading: () => const SkeletonCardList(itemCount: 4, cardHeight: 112),
      error: (err, _) {
        if (err is ApiException && err.requiresEnrollment) {
          return EmptyStateView(
            icon: LucideIcons.lock,
            title: 'Enrollment Required',
            subtitle: err.message,
            actionLabel: 'Browse Course',
            onAction: () =>
                context.push('/courses/${_selectedCourseRoom!.courseId}'),
          );
        }
        return ErrorRetryView(message: err.toString(), onRetry: onInvalidate);
      },
      data: (posts) {
        if (posts.isEmpty) {
          return EmptyStateView(
            icon: LucideIcons.messageSquarePlus,
            title: 'No discussions yet',
            subtitle: 'Start the first thread using the Post button below.',
            actionLabel: 'Create Post',
            onAction: _openComposeSheet,
          );
        }
        return RefreshIndicator(
          onRefresh: () async => onInvalidate(),
          child: ListView.separated(
            padding: ScreenInsets.tabListPadding(context),
            itemCount: posts.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, idx) {
              final post = posts[idx];
              final isMine = post.authorId == currentUserId;
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PostThreadScreen(initialPost: post),
                      ),
                    );
                    onInvalidate();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppAvatar(
                              name: post.authorName,
                              imageUrl: post.authorAvatarUrl,
                              radius: 16,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    post.authorName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (post.category != null)
                                    Text(
                                      post.category!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            if (isMine)
                              IconButton(
                                tooltip: 'Delete post',
                                onPressed: () =>
                                    _runMutation(context, () async {
                                      await ref
                                          .read(communityRepositoryProvider)
                                          .deletePost(post.id);
                                      onInvalidate();
                                    }),
                                icon: Icon(
                                  LucideIcons.trash2,
                                  size: 16,
                                  color: context.appColors.error,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          post.content,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Icon(
                              LucideIcons.thumbsUp,
                              size: 15,
                              color: context.appColors.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Text('${post.likes.length}'),
                            const SizedBox(width: AppSpacing.lg),
                            Icon(
                              LucideIcons.messageCircle,
                              size: 15,
                              color: context.appColors.textMuted,
                            ),
                            const SizedBox(width: 4),
                            Text('${post.replies.length} replies'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
