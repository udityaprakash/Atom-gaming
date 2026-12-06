import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/database/app_database.dart';
import '../../../core/services/security_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../access/models/access_entitlements.dart';
import '../../access/presentation/widgets/feature_gate.dart';
import '../../access/providers/access_provider.dart';
import '../providers/customer_provider.dart';
import 'widgets/add_edit_customer_dialog.dart';
import 'widgets/customer_profile_sheet.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 250) {
      ref.read(paginatedCustomersProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pagedState = ref.watch(paginatedCustomersProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'CUSTOMER DIRECTORY',
          style: GoogleFonts.orbitron(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1, color: AppColors.primary),
            tooltip: 'Add Customer',
            onPressed: () async {
              final currentCount = await ref
                  .read(customerRepositoryProvider)
                  .getCustomersCount();
              if (!context.mounted) return;
              final maxCustomers =
                  ref.read(accessLimitsProvider).maxCustomers;
              if (currentCount >= maxCustomers) {
                LockedFeatureDialog.showQuotaLimit(
                  context,
                  resourceName: 'Customers',
                  currentCount: currentCount,
                  maxAllowed: maxCustomers,
                );
                return;
              }
              await showDialog(
                context: context,
                builder: (_) => const AddEditCustomerDialog(),
              );
              await ref.read(paginatedCustomersProvider.notifier).refresh();
            },
          ),
        ],
      ),
      body: FeatureGate(
        feature: FeatureKey.customersDirectory,
        child: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (val) {
                ref.read(customerSearchQueryProvider.notifier).setQuery(val);
              },
              style: GoogleFonts.rajdhani(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search customer by name or phone...',
                hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted),
                prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.textMuted),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(customerSearchQueryProvider.notifier).setQuery('');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
              ),
            ),
          ),

          // Customers List (25-item infinite scroll, zero session queries until tapped)
          Expanded(
            child: Builder(
              builder: (context) {
                if (pagedState.isInitialLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (pagedState.error != null && pagedState.items.isEmpty) {
                  return Center(child: Text('Error: ${pagedState.error}'));
                }

                final customers = pagedState.items;
                if (customers.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.people_outline,
                            size: 48, color: AppColors.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          'No Customers Found',
                          style: GoogleFonts.orbitron(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _searchController.text.isNotEmpty
                              ? 'No match for "${_searchController.text}".'
                              : 'Register regular gamers to track visits and gaming history.',
                          style: GoogleFonts.rajdhani(color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  );
                }

                final itemCount =
                    customers.length + (pagedState.isLoadingMore ? 1 : 0);

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(paginatedCustomersProvider.notifier).refresh(),
                  child: ListView.separated(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: itemCount,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (index >= customers.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      return _buildCustomerCard(context, customers[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildCustomerCard(BuildContext context, Customer customer) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => CustomerProfileSheet(customer: customer),
        );
      },
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        borderColor: AppColors.cardBorder,
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: AppColors.primary.withValues(alpha: 0.2),
              child: Text(
                customer.name.isNotEmpty ? customer.name[0].toUpperCase() : 'C',
                style: GoogleFonts.orbitron(
                  color: AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.name,
                    style: GoogleFonts.rajdhani(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (customer.phone != null && customer.phone!.isNotEmpty)
                    Text(
                      customer.phone!,
                      style: GoogleFonts.rajdhani(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  if (customer.notes != null && customer.notes!.isNotEmpty)
                    Text(
                      customer.notes!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.rajdhani(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.textMuted),
            IconButton(
              icon: const Icon(Icons.delete_outline,
                  size: 18, color: AppColors.error),
              tooltip: 'Delete Customer',
              onPressed: () => _confirmDeleteCustomer(context, ref, customer),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCustomer(
      BuildContext context, WidgetRef ref, Customer customer) async {
    final stats = await ref
        .read(customerRepositoryProvider)
        .getCustomerStats(customer.id);
    if (!context.mounted) return;
    final sessionCount = stats.totalVisits;
    final security = ref.read(securityServiceProvider);

    final String warningMsg = sessionCount > 0
        ? 'Customer "${customer.name}" has $sessionCount past gaming session(s). If deleted, all past sessions will remain in your database as Guest User sessions, preserving complete financial and playtime records.\n\nAre you sure you want to delete this customer?'
        : 'Are you sure you want to permanently delete customer "${customer.name}"?';

    final confirmed = await security.authenticateAction(
      context,
      title: 'Delete Customer?',
      message: warningMsg,
      confirmLabel: 'DELETE CUSTOMER',
      isDestructive: true,
    );

    if (confirmed == true && context.mounted) {
      await ref.read(customerRepositoryProvider).deleteCustomer(customer.id);
      await ref.read(paginatedCustomersProvider.notifier).refresh();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sessionCount > 0
                  ? 'Customer deleted. Past sessions converted to Guest User.'
                  : 'Customer "${customer.name}" deleted.',
              style: GoogleFonts.rajdhani(fontWeight: FontWeight.bold),
            ),
            backgroundColor: AppColors.surfaceElevated,
          ),
        );
      }
    }
  }
}
