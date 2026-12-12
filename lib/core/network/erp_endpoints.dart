/// Paths on the central ERP ([Env.erpBaseUrl] is only its origin, e.g. https://erp.infracore-tech.com).
abstract final class ErpEndpoints {
  /// `?clientId=<registration number>`: the society, its server and its logo.
  static const client = '/api/mobile-app/client';
}
