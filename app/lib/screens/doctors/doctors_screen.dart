import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/async_loader.dart';
import '../../core/widgets/cards.dart';
import '../../core/widgets/state_views.dart';
import '../../models/doctor.dart';
import '../../navigation/app_router.dart';
import '../../services/doctor_service.dart';

/// Screen 7: active doctors with search (name or specialization).
class DoctorsScreen extends StatefulWidget {
  const DoctorsScreen({super.key});

  @override
  State<DoctorsScreen> createState() => _DoctorsScreenState();
}

class _DoctorsScreenState extends State<DoctorsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted && v.trim() != _query) setState(() => _query = v.trim());
    });
  }

  @override
  Widget build(BuildContext context) {
    final doctors = context.read<DoctorService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Doctors')),
      body: MaxWidth(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.sm),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name or specialization',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          _onSearch('');
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            // New key per query → reload from the API with the search term.
            child: AsyncLoader<List<Doctor>>(
              key: ValueKey(_query),
              load: () => doctors.list(search: _query),
              builder: (context, list, reload) {
                if (list.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: reload,
                    child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                      const SizedBox(height: 80),
                      EmptyView(
                        icon: Icons.person_search_outlined,
                        title: _query.isEmpty ? 'No doctors available' : 'No doctors found',
                        message: _query.isEmpty
                            ? 'There are no active doctors right now. Please check again later.'
                            : 'No doctor matches "$_query". Try another name or specialization.',
                      ),
                    ]),
                  );
                }
                return RefreshableList(
                  onRefresh: reload,
                  children: [
                    for (final d in list) ...[
                      DoctorCard(doctor: d, onTap: () => context.push(Routes.doctor(d.id))),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ],
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
