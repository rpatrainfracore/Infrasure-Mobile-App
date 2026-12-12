import 'package:community_app/tenant/auth.dart';
import 'package:community_app/tenant/client.dart';
import 'package:community_app/tenant/settings.dart';

/// Test societies (the app has none of its own: every society comes from the ERP).
const demoClients = [
  ClientConfig(clientId: 'skyline', regNo: '48210', name: 'Skyline Heights', baseUrl: 'https://skyline.infracore-tech.com', area: 'Satellite, Ahmedabad'),
  ClientConfig(clientId: 'greenmeadows', regNo: '51375', name: 'Green Meadows Society', baseUrl: 'https://greenmeadows.infracore-tech.com', area: 'Bopal, Ahmedabad'),
  ClientConfig(clientId: 'lakeview', regNo: '60482', name: 'Lakeview Residency', baseUrl: 'https://lakeview.infracore-tech.com', area: 'Vastrapur, Ahmedabad'),
  ClientConfig(clientId: 'sunrise', regNo: '39127', name: 'Sunrise Apartments', baseUrl: 'https://sunrise.infracore-tech.com', area: 'Prahlad Nagar, Ahmedabad', isActive: false),
];

/// Their demo servers: each society's own users and sign-in methods.
void installDemoServers() {
  MockAuthRepository.users.addAll({
    'skyline': {'demo': 'demo123', 'aditi': 'aditi123'},
    'greenmeadows': {'demo': 'green123'},
    'lakeview': {'demo': 'lake123'},
  });
  MockClientSettingsRepository.demo.addAll({
    'skyline': const ClientSettings(authMethods: AuthMethod.values, params: {'otpLength': 6}),
    'greenmeadows': const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.otp], params: {'otpLength': 6}),
    'lakeview': const ClientSettings(authMethods: [AuthMethod.password, AuthMethod.google]),
  });
}
