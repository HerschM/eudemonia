import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'preview_entries.dart';
import 'preview_world.dart';

/// The gallery: a thin strip with the entry's name, whose menu lists the entries, over the entry
/// itself. The entry is a whole app running in a phone-wide column, so what is below the strip is
/// the app as it is in `lib/`: the strip is the only thing in this folder that is drawn by hand.
class PreviewGallery extends StatefulWidget {
  /// The width of the phone column on a wide window (a Pixel 7a is 412 dp wide).
  static const double phoneWidth = 412;

  final String initialEntryId;

  const PreviewGallery({super.key, this.initialEntryId = PreviewEntries.appId});

  @override
  State<PreviewGallery> createState() => _PreviewGalleryState();
}

class _PreviewGalleryState extends State<PreviewGallery> {
  late String _entryId = widget.initialEntryId;

  @override
  Widget build(BuildContext context) {
    final entry = PreviewEntries.byId(_entryId);
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: PreviewGallery.phoneWidth),
          child: Column(
            children: [
              _GalleryStrip(entry: entry, onSelected: (id) => setState(() => _entryId = id)),
              Expanded(
                // The app below sees a phone-wide screen, not the window, and no status bar: the
                // strip is the top of the column. What it paints beyond its screen (the glow behind
                // the introduction) is cut off, as the edge of a phone cuts it.
                child: ClipRect(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final window = MediaQuery.of(context);
                      return MediaQuery(
                        data: window.copyWith(
                          size: constraints.biggest,
                          padding: window.padding.copyWith(top: 0),
                          viewPadding: window.viewPadding.copyWith(top: 0),
                        ),
                        child: PreviewEntryHost(key: ValueKey(entry.id), entry: entry),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GalleryStrip extends StatelessWidget {
  final PreviewEntry entry;
  final ValueChanged<String> onSelected;

  const _GalleryStrip({required this.entry, required this.onSelected});

  PopupMenuItem<String> _heading(String text) => PopupMenuItem<String>(
        enabled: false,
        height: 28,
        child: Text(
          text,
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: AppColors.textTertiary),
        ),
      );

  PopupMenuItem<String> _item(PreviewEntry e) => PopupMenuItem<String>(
        key: Key('preview_entry_${e.id}'),
        value: e.id,
        child: Row(
          children: [
            Expanded(child: Text(e.label, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary))),
            if (e.id == entry.id) const Icon(Icons.check, size: 16, color: AppColors.accentAction),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceElevated,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 40,
          child: PopupMenuButton<String>(
            key: const Key('preview_gallery_menu'),
            tooltip: 'Choose what to preview',
            color: AppColors.surfaceElevated,
            position: PopupMenuPosition.under,
            onSelected: onSelected,
            itemBuilder: (_) => [
              _heading('IN THE APP'),
              for (final e in PreviewEntries.production) _item(e),
              const PopupMenuDivider(),
              _heading('NOT IN THE APP YET'),
              _item(PreviewEntries.designMocks),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Text(
                    'PREVIEW',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: AppColors.textTertiary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.label,
                      key: const Key('preview_gallery_entry_label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down, color: AppColors.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Runs one entry: the mock world is built (filling the in-memory stores takes a moment), then the
/// entry's app runs on it. Leaving the entry throws the world away, so every visit starts as new.
class PreviewEntryHost extends StatefulWidget {
  final PreviewEntry entry;

  const PreviewEntryHost({super.key, required this.entry});

  @override
  State<PreviewEntryHost> createState() => _PreviewEntryHostState();
}

class _PreviewEntryHostState extends State<PreviewEntryHost> {
  late final Future<ProviderContainer>? _world = _createWorld();

  Future<ProviderContainer>? _createWorld() {
    final spec = widget.entry.world;
    return spec == null ? null : PreviewWorld.create(spec);
  }

  @override
  void dispose() {
    _world?.then((container) => container.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final world = _world;
    if (world == null) return widget.entry.app(context);
    return FutureBuilder<ProviderContainer>(
      future: world,
      builder: (context, snapshot) {
        final container = snapshot.data;
        if (container == null) return const ColoredBox(color: AppColors.background);
        return UncontrolledProviderScope(container: container, child: widget.entry.app(context));
      },
    );
  }
}
