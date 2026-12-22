import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/game_expansions_section.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/services/service_locator.dart';

/// For an expansion's page: links back to every game it expands, then the
/// expansions of its main base game with this one outlined. The main base game
/// is the first parent that is not itself an expansion (7 Wonders: Cities
/// expands both 7 Wonders and 7 Wonders: Leaders). A parent that fails to load
/// is left out; with none loaded the section is hidden.
class ExpansionParentsSection extends StatefulWidget {
  final Game expansion;

  const ExpansionParentsSection({super.key, required this.expansion});

  @override
  State<ExpansionParentsSection> createState() =>
      _ExpansionParentsSectionState();
}

class _ExpansionParentsSectionState extends State<ExpansionParentsSection> {
  Future<List<Game>>? _parents;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parents ??= _loadParents();
  }

  Future<List<Game>> _loadParents() async {
    final fetcher = context.gameDetailFetcher;
    final loaded = await Future.wait(
      widget.expansion.expands.map(
        (id) =>
            fetcher.fetchGame(id).then<Game?>((g) => g, onError: (_) => null),
      ),
    );
    return loaded.whereType<Game>().toList();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Game>>(
      future: _parents,
      builder: (context, snapshot) {
        final parents = snapshot.data;
        if (parents == null || parents.isEmpty) return const SizedBox.shrink();
        final main = parents.firstWhere(
          (p) => !p.isExpansion,
          orElse: () => parents.first,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildParentLinks(context, parents),
            GameExpansionsSection(
              key: ValueKey('expansions-of-${main.id}'),
              baseGame: main,
              currentId: widget.expansion.id,
            ),
          ],
        );
      },
    );
  }

  Widget _buildParentLinks(BuildContext context, List<Game> parents) {
    return Padding(
      key: const ValueKey('expansion-parents'),
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text(
            'Expands',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          for (final parent in parents)
            ActionChip(
              key: ValueKey('expansion-parent-${parent.id}'),
              avatar: Icon(
                parent.isExpansion ? Icons.extension : Icons.casino,
                size: 16,
              ),
              label: Text(parent.name),
              onPressed: () => context.push(r.Router.gameDetailPath(parent)),
            ),
        ],
      ),
    );
  }
}
