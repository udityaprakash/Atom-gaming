import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/widgets/neon_button.dart';
import '../../../../shared/widgets/privacy_policy_sheet.dart';
import '../../providers/auth_provider.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();

  final _ownerNameController = TextEditingController();
  final _shopNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _verbalAddressController = TextEditingController();
  final _latController = TextEditingController();
  final _lngController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  bool _isDetectingLocation = false;
  String? _locationStatusMessage;
  bool _hasLocationPermission = false;
  bool _isGpsLocked = false;
  Timer? _errorTimer;

  @override
  void initState() {
    super.initState();
    _ownerNameController.addListener(_onFieldChanged);
    _shopNameController.addListener(_onFieldChanged);
    _emailController.addListener(_onFieldChanged);
    _phoneController.addListener(_onFieldChanged);
    _verbalAddressController.addListener(_onFieldChanged);
    _passwordController.addListener(_onFieldChanged);

    // Clear carry-forward errors and show prominent location disclosure
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authNotifierProvider.notifier).clearError();
      _checkLocationConsentAndDetect();
    });
  }

  void _onFieldChanged() {
    if (ref.read(authNotifierProvider).errorMessage != null) {
      _errorTimer?.cancel();
      ref.read(authNotifierProvider.notifier).clearError();
    }
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _ownerNameController.removeListener(_onFieldChanged);
    _shopNameController.removeListener(_onFieldChanged);
    _emailController.removeListener(_onFieldChanged);
    _phoneController.removeListener(_onFieldChanged);
    _verbalAddressController.removeListener(_onFieldChanged);
    _passwordController.removeListener(_onFieldChanged);

    _ownerNameController.dispose();
    _shopNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _verbalAddressController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Displays Google Play required Prominent Disclosure before requesting location
  Future<void> _checkLocationConsentAndDetect() async {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.always || permission == LocationPermission.whileInUse) {
      await _executeLocationDetection();
      return;
    }

    if (!mounted) return;

    final userAgreed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.cardBorder, width: 1.5),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        actionsPadding: const EdgeInsets.all(16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.location_on, color: AppColors.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'LOCATION DISCLOSURE',
                style: GoogleFonts.orbitron(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Atom collects precise location data (GPS coordinates) during merchant signup solely to identify and set your physical gaming arena/shop location for account registration.',
              style: GoogleFonts.rajdhani(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '• Transmission: Coordinates are sent securely via HTTPS to our cloud backend.\n'
              '• Usage: Account registration & store mapping only.\n'
              '• Background: Atom never tracks your location in the background.',
              style: GoogleFonts.rajdhani(
                fontSize: 12,
                color: AppColors.textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () => PrivacyPolicySheet.show(context),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.privacy_tip_outlined, size: 14, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Read our Privacy Policy',
                    style: GoogleFonts.rajdhani(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'ENTER MANUALLY',
              style: GoogleFonts.rajdhani(
                color: AppColors.textMuted,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          NeonButton(
            label: 'AGREE & DETECT',
            icon: Icons.my_location,
            color: AppColors.primary,
            height: 38,
            fontSize: 11,
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (userAgreed == true && mounted) {
      await _executeLocationDetection();
    } else if (mounted) {
      setState(() {
        _isDetectingLocation = false;
        _locationStatusMessage = 'Manual entry mode. Please type address and coordinates below.';
      });
    }
  }

  Future<void> _executeLocationDetection() async {
    setState(() {
      _isDetectingLocation = true;
      _locationStatusMessage = 'Detecting GPS location...';
    });

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isDetectingLocation = false;
            _hasLocationPermission = false;
            _locationStatusMessage = 'Location services are disabled on device.';
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isDetectingLocation = false;
              _hasLocationPermission = false;
              _locationStatusMessage = 'Location permission denied. Tap to retry or enter below.';
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isDetectingLocation = false;
            _hasLocationPermission = false;
            _locationStatusMessage = 'Location permission permanently denied. Please enter coordinates manually.';
          });
        }
        return;
      }

      // Permission granted - get position
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );

      if (mounted) {
        setState(() {
          _isDetectingLocation = false;
          _hasLocationPermission = true;
          _isGpsLocked = true;
          _latController.text = position.latitude.toStringAsFixed(6);
          _lngController.text = position.longitude.toStringAsFixed(6);
          _locationStatusMessage =
              'GPS Acquired & Locked: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDetectingLocation = false;
          _hasLocationPermission = false;
          _isGpsLocked = false;
          _locationStatusMessage = 'Notice: Could not acquire location automatically ($e)';
        });
      }
    }
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter a password';
    }
    if (value.length < 6) {
      return 'Min 6 characters required';
    }
    final hasLetter = RegExp(r'[a-zA-Z]').hasMatch(value);
    final hasDigit = RegExp(r'[0-9]').hasMatch(value);
    final hasSpecial = RegExp(r'[^a-zA-Z0-9]').hasMatch(value);

    if (!hasLetter || !hasDigit || !hasSpecial) {
      return 'Must mix letters, numbers & special character';
    }
    return null;
  }

  Future<void> _handleSignup() async {
    if (!_formKey.currentState!.validate()) return;

    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());

    if (lat == null || lat < -90 || lat > 90) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid Latitude (must be between -90 and 90)'), backgroundColor: AppColors.error),
      );
      return;
    }

    if (lng == null || lng < -180 || lng > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid Longitude (must be between -180 and 180)'), backgroundColor: AppColors.error),
      );
      return;
    }

    final success = await ref.read(authNotifierProvider.notifier).signup(
          ownerName: _ownerNameController.text.trim(),
          shopName: _shopNameController.text.trim(),
          email: _emailController.text.trim(),
          phoneNumber: _phoneController.text.trim(),
          verbalAddress: _verbalAddressController.text.trim(),
          latitude: lat,
          longitude: lng,
          password: _passwordController.text,
        );

    if (success && mounted) {
      context.go('/');
    } else if (mounted) {
      // Auto-fade error message after 5 seconds
      _errorTimer?.cancel();
      _errorTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) {
          ref.read(authNotifierProvider.notifier).clearError();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'MERCHANT SIGNUP',
          style: GoogleFonts.orbitron(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.2),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () {
            ref.read(authNotifierProvider.notifier).clearError();
            context.pop();
          },
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Subtitle
                    Text(
                      'Register Gaming Lounge / Parlour',
                      style: GoogleFonts.orbitron(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.secondary,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Set up your store location and credentials to start managing sessions.',
                      style: GoogleFonts.rajdhani(fontSize: 13, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 18),

                    // Location Permission & Status Banner
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hasLocationPermission
                            ? AppColors.available.withValues(alpha: 0.1)
                            : AppColors.endingSoon.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _hasLocationPermission
                              ? AppColors.available.withValues(alpha: 0.6)
                              : AppColors.endingSoon.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (_isDetectingLocation)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                            )
                          else
                            Icon(
                              _hasLocationPermission ? Icons.location_on : Icons.location_searching,
                              color: _hasLocationPermission ? AppColors.available : AppColors.endingSoon,
                              size: 20,
                            ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'GPS STORE LOCATION',
                                  style: GoogleFonts.orbitron(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: _hasLocationPermission ? AppColors.available : AppColors.endingSoon,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _locationStatusMessage ?? 'Auto-detecting your lounge coordinates...',
                                  style: GoogleFonts.rajdhani(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.refresh, size: 20, color: AppColors.primary),
                            tooltip: 'Re-detect GPS location',
                            onPressed: _isDetectingLocation ? null : _checkLocationConsentAndDetect,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Error Banner
                    if (authState.errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.occupied.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.occupied.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: AppColors.occupied, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                authState.errorMessage!,
                                style: GoogleFonts.rajdhani(
                                  color: AppColors.occupied,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Shop Name & Owner Name Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('SHOP / PARLOUR NAME'),
                              TextFormField(
                                controller: _shopNameController,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: _buildInputDecoration('e.g. Cyber Realm PS5', Icons.storefront),
                                validator: (v) =>
                                    (v == null || v.trim().length < 2) ? 'Min 2 characters' : null,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('OWNER NAME'),
                              TextFormField(
                                controller: _ownerNameController,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: _buildInputDecoration('e.g. Rahul Sharma', Icons.person_outline),
                                validator: (v) =>
                                    (v == null || v.trim().length < 2) ? 'Min 2 characters' : null,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Email & Phone Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('EMAIL ADDRESS'),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: _buildInputDecoration('owner@gaming.com', Icons.email_outlined),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Email is required';
                                  if (!v.contains('@') || !v.contains('.')) return 'Invalid email';
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('PHONE NUMBER'),
                              TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: _buildInputDecoration('+91 9876543210', Icons.phone_outlined),
                                validator: (v) =>
                                    (v == null || v.trim().length < 7) ? 'Min 7 digits' : null,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Verbal Address
                    _buildLabel('SHOP PHYSICAL ADDRESS'),
                    TextFormField(
                      controller: _verbalAddressController,
                      style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                      decoration: _buildInputDecoration('Shop 12, Arcade Mall, MG Road', Icons.map_outlined),
                      validator: (v) =>
                          (v == null || v.trim().length < 3) ? 'Address must be at least 3 characters' : null,
                    ),
                    const SizedBox(height: 14),

                    // Latitude & Longitude (Coordinates) Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _buildLabel('LATITUDE (-90 to 90)'),
                                  if (_isGpsLocked)
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _isGpsLocked = false;
                                          _locationStatusMessage = 'Manual entry mode. Edit coordinates below.';
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Text(
                                          'Unlock',
                                          style: GoogleFonts.rajdhani(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                            decoration: TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              TextFormField(
                                controller: _latController,
                                readOnly: _isGpsLocked,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                style: GoogleFonts.rajdhani(
                                  color: _isGpsLocked ? AppColors.textSecondary : AppColors.textPrimary,
                                  fontSize: 14,
                                ),
                                decoration: _buildInputDecoration(
                                  'e.g. 19.0760',
                                  _isGpsLocked ? Icons.lock_outline : Icons.my_location,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Required';
                                  final n = double.tryParse(v.trim());
                                  if (n == null || n < -90 || n > 90) return 'Invalid';
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _buildLabel('LONGITUDE (-180 to 180)'),
                                  if (_isGpsLocked)
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _isGpsLocked = false;
                                          _locationStatusMessage = 'Manual entry mode. Edit coordinates below.';
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Text(
                                          'Unlock',
                                          style: GoogleFonts.rajdhani(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                            decoration: TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              TextFormField(
                                controller: _lngController,
                                readOnly: _isGpsLocked,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                                style: GoogleFonts.rajdhani(
                                  color: _isGpsLocked ? AppColors.textSecondary : AppColors.textPrimary,
                                  fontSize: 14,
                                ),
                                decoration: _buildInputDecoration(
                                  'e.g. 72.8777',
                                  _isGpsLocked ? Icons.lock_outline : Icons.explore_outlined,
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return 'Required';
                                  final n = double.tryParse(v.trim());
                                  if (n == null || n < -180 || n > 180) return 'Invalid';
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Password & Confirm Password Row
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('PASSWORD'),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: 'Letters, digits & symbol',
                                  hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted, fontSize: 11),
                                  prefixIcon: const Icon(Icons.lock_outline, color: AppColors.primary, size: 18),
                                  suffixIcon: IconButton(
                                    icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility,
                                        size: 18, color: AppColors.textMuted),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                  filled: true,
                                  fillColor: AppColors.surface,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
                                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
                                ),
                                validator: _validatePassword,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildLabel('CONFIRM PASSWORD'),
                              TextFormField(
                                controller: _confirmPasswordController,
                                obscureText: _obscureConfirmPassword,
                                style: GoogleFonts.rajdhani(color: AppColors.textPrimary, fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: '••••••',
                                  hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted),
                                  prefixIcon: const Icon(Icons.lock_reset, color: AppColors.primary, size: 18),
                                  suffixIcon: IconButton(
                                    icon: Icon(_obscureConfirmPassword ? Icons.visibility_off : Icons.visibility,
                                        size: 18, color: AppColors.textMuted),
                                    onPressed: () =>
                                        setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                                  ),
                                  filled: true,
                                  fillColor: AppColors.surface,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
                                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
                                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
                                ),
                                validator: (v) {
                                  if (v != _passwordController.text) {
                                    return 'Passwords do not match';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Signup Action Button
                    NeonButton(
                      label: authState.isLoading ? 'CREATING ACCOUNT...' : 'CREATE MERCHANT ACCOUNT',
                      icon: authState.isLoading ? null : Icons.how_to_reg,
                      color: AppColors.available,
                      height: 48,
                      fontSize: 13,
                      onPressed: authState.isLoading ? null : _handleSignup,
                    ),
                    const SizedBox(height: 18),

                    // Switch back to Login
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Already registered? ',
                          style: GoogleFonts.rajdhani(color: AppColors.textSecondary, fontSize: 14),
                        ),
                        GestureDetector(
                          onTap: () {
                            ref.read(authNotifierProvider.notifier).clearError();
                            context.pop();
                          },
                          child: Text(
                            'Sign In',
                            style: GoogleFonts.rajdhani(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Google Play required Privacy Policy & Terms Link
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'By registering, you agree to our ',
                          style: GoogleFonts.rajdhani(color: AppColors.textMuted, fontSize: 12),
                        ),
                        GestureDetector(
                          onTap: () => PrivacyPolicySheet.show(context),
                          child: Text(
                            'Privacy Policy',
                            style: GoogleFonts.rajdhani(
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: GoogleFonts.orbitron(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: AppColors.textSecondary,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration(String hint, IconData prefixIcon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.rajdhani(color: AppColors.textMuted),
      prefixIcon: Icon(prefixIcon, color: AppColors.primary, size: 18),
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.cardBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
    );
  }
}
