import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repository/support_case_repository_impl.dart';
import '../../../domain/repository/messaging/support_case_repository.dart';
import '../request/api_provider.dart';

final supportCaseRepositoryProvider = Provider<SupportCaseRepository>(
  (ref) => SupportCaseRepositoryImpl(ref.watch(apiClientProvider)),
);
