import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/diagnostics.dart';
import '../../../core/load.dart';
import '../../../core/style.dart';
import '../domain/cities.dart';

typedef ArtworkLoader = Future<String> Function(Uri);

class Carousel extends StatelessWidget {
  const Carousel(
    this.cities,
    this.selected,
    this.onSelect,
    this.artwork, {
    super.key,
  });
  final List<City> cities;
  final String? selected;
  final ValueChanged<String> onSelect;
  final ArtworkLoader artwork;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Android can report zero constraints before its first viewport update.
      if (box.maxWidth <= 16 || !box.hasBoundedWidth) {
        return const SizedBox.shrink();
      }
      final width = min(296.0, box.maxWidth * .86);
      final fraction = width / box.maxWidth;
      return _Pages(
        key: ValueKey(fraction),
        fraction: fraction,
        width: width,
        carousel: this,
      );
    },
  );
}

class _Pages extends StatefulWidget {
  const _Pages({
    super.key,
    required this.fraction,
    required this.width,
    required this.carousel,
  });
  final double fraction, width;
  final Carousel carousel;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  late final pages = PageController(viewportFraction: widget.fraction);
  int index = 0;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void move(int target) {
    final duration = fade(context);
    if (duration == Duration.zero) {
      pages.jumpToPage(target);
    } else {
      pages.animateToPage(target, duration: duration, curve: Curves.easeOut);
    }
  }

  @override
  void didUpdateWidget(_Pages oldWidget) {
    super.didUpdateWidget(oldWidget);
    final c = widget.carousel;
    if (c.selected != oldWidget.carousel.selected && c.selected != null) {
      final target = c.cities.indexWhere((city) => city.name == c.selected);
      if (target >= 0 && target != index) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && pages.hasClients) move(target);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.carousel;
    final last = max(0, c.cities.length - (1 / widget.fraction).floor());
    return Column(
      children: [
        Row(
          children: [
            const Expanded(child: Text('Destinations', style: heading)),
            IconButton(
              onPressed: index > 0 ? () => move(index - 1) : null,
              tooltip: 'Previous city',
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              onPressed: index < last ? () => move(index + 1) : null,
              tooltip: 'Next city',
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        SizedBox(
          height:
              (widget.width - 14) * 2 / 3 +
              max(56.0, MediaQuery.textScalerOf(context).scale(22) + 24),
          child: c.cities.isEmpty
              ? const DecoratedBox(
                  decoration: BoxDecoration(color: line, borderRadius: radius),
                  child: SizedBox.expand(),
                )
              : PageView.builder(
                  controller: pages,
                  padEnds: false,
                  itemCount: c.cities.length,
                  onPageChanged: (i) => setState(() => index = i),
                  itemBuilder: (context, i) {
                    final city = c.cities[i];
                    final active = city.name == c.selected;
                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Semantics(
                        button: true,
                        selected: active,
                        label: 'Choose ${city.name} as destination',
                        child: Material(
                          color: Colors.white,
                          clipBehavior: Clip.antiAlias,
                          shape: RoundedRectangleBorder(
                            borderRadius: radius,
                            side: BorderSide(
                              color: active ? ocean : line,
                              width: active ? 3 : 1,
                            ),
                          ),
                          child: InkWell(
                            onTap: () => c.onSelect(city.name),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ColoredBox(
                                    color: soft,
                                    child: city.image == null
                                        ? const Icon(
                                            Icons.location_city_outlined,
                                            color: ocean,
                                            size: 48,
                                          )
                                        : _Artwork(
                                            city.image!,
                                            c.artwork,
                                            key: ValueKey(city.image),
                                          ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: ExcludeSemantics(
                                          child: Text(
                                            city.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: heading.copyWith(
                                              fontSize: 18,
                                            ),
                                          ),
                                        ),
                                      ),
                                      gap,
                                      AnimatedSwitcher(
                                        duration: fade(context),
                                        child: Icon(
                                          active
                                              ? Icons.check_circle
                                              : Icons.arrow_forward_rounded,
                                          key: ValueKey(active),
                                          color: ocean,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _Artwork extends StatefulWidget {
  const _Artwork(this.url, this.load, {super.key});
  final Uri url;
  final ArtworkLoader load;
  @override
  State<_Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<_Artwork> {
  late Future<String> request = widget.load(widget.url);
  Widget fallback(Object error) {
    reportFailure(
      error is Failure ? error : const Failure(Operation.artwork, Problem.data),
    );
    return Center(
      child: TextButton.icon(
        onPressed: () {
          final next = widget.load(widget.url);
          setState(() {
            request = next;
          });
        },
        icon: const Icon(Icons.refresh),
        label: const Text('Retry image'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          snapshot.hasError) {
        return fallback(snapshot.error!);
      }
      if (!snapshot.hasData) {
        return const Center(
          child: Icon(Icons.landscape_outlined, size: 44, color: ocean),
        );
      }
      return SvgPicture.string(
        snapshot.data!,
        key: ObjectKey(request),
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, e, _) => fallback(e),
      );
    },
  );
}
