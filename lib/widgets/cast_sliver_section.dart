import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models.dart';
import '../services/api_client.dart';
import 'universal_image.dart';

enum MediaInfoTab { details, cast }

class MediaTabToggle extends StatelessWidget {
  final MediaInfoTab selectedTab;
  final ValueChanged<MediaInfoTab> onChanged;

  const MediaTabToggle({
    super.key,
    required this.selectedTab,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<MediaInfoTab>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          side: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        segments: const [
          ButtonSegment<MediaInfoTab>(
            value: MediaInfoTab.details,
            icon: Icon(Icons.notes_rounded, size: 18),
            label: Text('Details'),
          ),
          ButtonSegment<MediaInfoTab>(
            value: MediaInfoTab.cast,
            icon: Icon(Icons.people_outline_rounded, size: 18),
            label: Text('Cast'),
          ),
        ],
        selected: {selectedTab},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) {
            onChanged(selection.first);
          }
        },
      ),
    );
  }
}

List<Widget> buildCastSlivers({
  required BuildContext context,
  required bool isLoading,
  required bool hasError,
  required List<CastMember>? cast,
  required VoidCallback onRetry,
  bool splitGuestStars = false,
  bool compactHeaders = false,
}) {
  final theme = Theme.of(context);

  if (isLoading || (cast == null && !hasError)) {
    return [
      SliverFillRemaining(
        hasScrollBody: false,
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ),
    ];
  }

  if (hasError || cast == null) {
    return [
      SliverFillRemaining(
        hasScrollBody: false,
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 40,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Failed to load cast',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  if (cast.isEmpty) {
    return [
      SliverFillRemaining(
        hasScrollBody: false,
        child: ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_off_outlined,
                    size: 40,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No cast information available.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  if (!splitGuestStars) {
    return [
      _buildSectionHeader(
        context: context,
        title: 'Cast',
        count: cast.length,
        compact: compactHeaders,
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _CastMemberCard(member: cast[index]),
          childCount: cast.length,
        ),
      ),
    ];
  }

  final mainCast = cast.where((m) => !m.isGuestStar).toList();
  final guestStars = cast.where((m) => m.isGuestStar).toList();
  final slivers = <Widget>[];

  if (mainCast.isNotEmpty) {
    slivers.add(
      _buildSectionHeader(
        context: context,
        title: guestStars.isNotEmpty ? 'Main Cast' : 'Cast',
        count: mainCast.length,
        compact: compactHeaders,
      ),
    );
    slivers.add(
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _CastMemberCard(member: mainCast[index]),
          childCount: mainCast.length,
        ),
      ),
    );
  }

  if (guestStars.isNotEmpty) {
    slivers.add(
      _buildSectionHeader(
        context: context,
        title: 'Guest Stars',
        count: guestStars.length,
        compact: compactHeaders,
        topPadding: mainCast.isNotEmpty ? 12 : 4,
      ),
    );
    slivers.add(
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _CastMemberCard(member: guestStars[index]),
          childCount: guestStars.length,
        ),
      ),
    );
  }

  return slivers;
}

Widget _buildSectionHeader({
  required BuildContext context,
  required String title,
  required int count,
  required bool compact,
  double topPadding = 4,
}) {
  final theme = Theme.of(context);
  return SliverToBoxAdapter(
    child: ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, topPadding, 16, 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: compact
                  ? theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    )
                  : theme.textTheme.titleLarge,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.45,
                  ),
                ),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CastMemberCard extends StatefulWidget {
  final CastMember member;

  const _CastMemberCard({required this.member});

  @override
  State<_CastMemberCard> createState() => _CastMemberCardState();
}

class _CastMemberCardState extends State<_CastMemberCard> {
  bool _isOpeningImdb = false;

  Future<void> _openImdbProfile() async {
    if (_isOpeningImdb) return;
    if (widget.member.personId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('IMDb ID not available')),
      );
      return;
    }

    setState(() => _isOpeningImdb = true);
    final imdbId = await ApiClient.instance.fetchPersonImdbId(
      widget.member.personId,
    );
    if (!mounted) return;
    setState(() => _isOpeningImdb = false);

    if (imdbId == null || imdbId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('IMDb ID not available')),
      );
      return;
    }

    final uri = Uri.parse('https://www.imdb.com/name/$imdbId/');
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open link')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open link')),
      );
    }
  }

  Widget _buildAvatarFallback(ThemeData theme) {
    return Container(
      width: 48,
      height: 60,
      color: theme.colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_outline_rounded,
        size: 24,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final member = widget.member;
    final hasImage =
        member.profileUrl != null && member.profileUrl!.trim().isNotEmpty;
    final role = member.character.trim();

    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          color: theme.colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: InkWell(
            onTap: _openImdbProfile,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: hasImage
                        ? UniversalImage(
                            imageUrl: member.profileUrl!,
                            width: 48,
                            height: 60,
                            fit: BoxFit.cover,
                            memCacheWidth: 144,
                            errorWidget: (_, _, _) =>
                                _buildAvatarFallback(theme),
                          )
                        : _buildAvatarFallback(theme),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (role.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            role,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (member.episodeCount != null &&
                      member.episodeCount! > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.45,
                          ),
                        ),
                      ),
                      child: Text(
                        '${member.episodeCount} ${member.episodeCount == 1 ? 'ep' : 'eps'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (_isOpeningImdb) ...[
                    const SizedBox(width: 10),
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}