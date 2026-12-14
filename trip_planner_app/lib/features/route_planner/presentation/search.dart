import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/style.dart';
import 'planner.dart';

class SearchCard extends StatelessWidget {
  const SearchCard({super.key});
  @override
  Widget build(BuildContext context) {
    final bloc = context.read<TripPlannerBloc>();
    return BlocSelector<
      TripPlannerBloc,
      TripPlannerState,
      (List<String>, String?, String?)
    >(
      selector: (s) => (s.names, s.from, s.to),
      builder: (context, values) {
        final (names, from, to) = values;
        return Panel(
          Column(
            children: [
              Row(
                children: [
                  const Expanded(child: Text('Your route', style: heading)),
                  IconButton.filledTonal(
                    tooltip: 'Swap cities',
                    style: IconButton.styleFrom(
                      backgroundColor: soft,
                      foregroundColor: ocean,
                    ),
                    icon: const Icon(Icons.swap_vert_rounded),
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      bloc.add(CitiesSwapped());
                    },
                  ),
                ],
              ),
              gap,
              _CityField(
                'From',
                Icons.flight_takeoff,
                names,
                from,
                (v) => bloc.add(DepartureChanged(v)),
              ),
              const SizedBox(height: 16),
              _CityField(
                'To',
                Icons.flight_land,
                names,
                to,
                (v) => bloc.add(DestinationChanged(v)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CityField extends StatefulWidget {
  const _CityField(this.label, this.icon, this.names, this.value, this.select);
  final String label;
  final IconData icon;
  final List<String> names;
  final String? value;
  final ValueChanged<String?> select;
  @override
  State<_CityField> createState() => _CityFieldState();
}

class _CityFieldState extends State<_CityField> {
  late final controller = TextEditingController(text: widget.value);
  final focus = FocusNode();
  bool editing = false;
  @override
  void didUpdateWidget(_CityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      if (widget.value != null || !editing) {
        final text = widget.value ?? '';
        controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      editing = false;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  Iterable<String> matches(String text) => widget.names.where(
    (s) => s.toLowerCase().contains(text.trim().toLowerCase()),
  );
  @override
  Widget build(BuildContext context) => Autocomplete<String>(
    textEditingController: controller,
    focusNode: focus,
    optionsViewOpenDirection: OptionsViewOpenDirection.mostSpace,
    optionsBuilder: (value) => matches(value.text),
    onSelected: (value) {
      editing = false;
      focus.unfocus();
      widget.select(value);
    },
    fieldViewBuilder: (context, controller, focus, submit) =>
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) {
            final invalid =
                value.text.isNotEmpty && matches(value.text).isEmpty;
            return TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => submit(),
              onChanged: (text) {
                if (widget.value != null && text != widget.value) {
                  editing = true;
                  widget.select(null);
                }
              },
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: 'Choose a city',
                prefixIcon: Icon(widget.icon),
                errorText: invalid ? 'No matching cities' : null,
                errorMaxLines: 3,
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear ${widget.label}',
                        onPressed: () {
                          controller.clear();
                          widget.select(null);
                          focus.requestFocus();
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            );
          },
        ),
  );
}
