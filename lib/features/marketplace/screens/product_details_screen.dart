import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_colors.dart';
import '../../../models/marketplace_item_model.dart';
import '../../../providers/marketplace_provider.dart';

/// Normalizes a contact phone number for WhatsApp international format (e.g. 919876543210).
/// - Uses seller's WhatsApp number first.
/// - Falls back to the seller's regular phone number if WhatsApp number is empty.
/// - Removes non-digits.
/// - Removes leading zero when appropriate (e.g. 09876543210 -> 9876543210).
/// - Adds 91 country code to valid 10-digit Indian numbers.
/// - Returns null if no valid number exists.
String? normalizeWhatsAppNumber(String? phone, {String? fallbackPhone}) {
  String raw = (phone != null && phone.trim().isNotEmpty) ? phone.trim() : '';
  if (raw.isEmpty && fallbackPhone != null && fallbackPhone.trim().isNotEmpty) {
    raw = fallbackPhone.trim();
  }
  if (raw.isEmpty) return null;

  // Extract all numeric digits
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;

  // If number starts with leading 0 (e.g. 09876543210), strip the leading zero(s)
  if (digits.startsWith('0')) {
    digits = digits.replaceFirst(RegExp(r'^0+'), '');
  }

  // If 10-digit Indian number, prepend country code '91'
  if (digits.length == 10) {
    digits = '91$digits';
  }

  // Valid international numbers typically have at least 10 digits and at most 15 digits (E.164)
  if (digits.length < 10 || digits.length > 15) {
    return null;
  }

  return digits;
}

/// Generates the native WhatsApp URI (whatsapp://send?phone=...&text=...).
Uri generateNativeWhatsAppUri(String waNumber, String title, double price) {
  final message =
      'Hi, I am interested in your ReNote listing: $title (₹${price.toStringAsFixed(0)})';
  return Uri.parse(
    'whatsapp://send?phone=$waNumber&text=${Uri.encodeComponent(message)}',
  );
}

/// Generates the web WhatsApp fallback URI (https://wa.me/...?text=...).
Uri generateWebWhatsAppUri(String waNumber, String title, double price) {
  final message =
      'Hi, I am interested in your ReNote listing: $title (₹${price.toStringAsFixed(0)})';
  return Uri.parse(
    'https://wa.me/$waNumber?text=${Uri.encodeComponent(message)}',
  );
}

class ProductDetailsScreen extends ConsumerStatefulWidget {
  final MarketplaceItemModel item;

  const ProductDetailsScreen({super.key, required this.item});

  @override
  ConsumerState<ProductDetailsScreen> createState() =>
      _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends ConsumerState<ProductDetailsScreen> {
  late MarketplaceItemModel _item;
  double _userRating = 5.0;
  bool _isRatingExpanded = false;
  double _selectedRating = 5.0;
  bool _isSubmittingRating = false;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
  }

  Future<void> _makeCall(String phoneNumber) async {
    final clean = phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (clean.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Seller phone number is not available'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }
    final uri = Uri.parse('tel:$clean');
    try {
      final launched = await launchUrl(uri);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open phone dialer for $phoneNumber'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open phone dialer for $phoneNumber'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _openWhatsApp(
    String? phone,
    String title,
    double price, {
    String? fallbackPhone,
  }) async {
    final waNumber = normalizeWhatsAppNumber(
      phone,
      fallbackPhone: fallbackPhone,
    );

    if (waNumber == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Seller contact number is not available for WhatsApp'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    final nativeUri = generateNativeWhatsAppUri(waNumber, title, price);
    final webUri = generateWebWhatsAppUri(waNumber, title, price);

    try {
      // 1. Attempt to launch native WhatsApp application
      bool launched = false;
      try {
        launched = await launchUrl(
          nativeUri,
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        launched = false;
      }

      // 2. If native WhatsApp launch did not succeed, fall back to https://wa.me/ web link
      if (!launched) {
        launched = await launchUrl(
          webUri,
          mode: LaunchMode.externalApplication,
        );
      }

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not launch WhatsApp or open web browser'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not launch WhatsApp'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _shareListing() async {
    final text =
        'Check out "${_item.title}" on ReNote Marketplace for ₹${_item.price.toStringAsFixed(0)}!\nContact Seller: ${_item.phone}';
    // ignore: deprecated_member_use
    await Share.share(text, subject: _item.title);
  }

  Future<void> _submitRating() async {
    if (_isSubmittingRating) return;
    setState(() => _isSubmittingRating = true);
    try {
      await ref
          .read(marketplaceProvider.notifier)
          .rateItem(_item.id, _selectedRating);
      if (mounted) {
        final updatedItem = ref
            .read(marketplaceProvider)
            .items
            .firstWhere((it) => it.id == _item.id, orElse: () => _item);
        setState(() {
          _item = updatedItem;
          _userRating = _selectedRating;
          _isRatingExpanded = false;
          _isSubmittingRating = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rating submitted successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmittingRating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit rating: $e')),
        );
      }
    }
  }

  void _showFullscreenImage(String imageUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
                errorWidget: (ctx, url, err) => const Center(
                  child: Icon(
                    Icons.broken_image,
                    color: Colors.white54,
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final marketplaceState = ref.watch(marketplaceProvider);
    final activeItem = marketplaceState.items.firstWhere(
      (it) => it.id == _item.id,
      orElse: () => _item,
    );
    _item = activeItem;
    final isFav = marketplaceState.isItemFavorite(_item);
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 0,
    );
    final resolvedImageUrl = ApiConstants.resolveImageUrl(_item.image);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBg : AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(
            LucideIcons.arrowLeft,
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(
              isFav ? Icons.favorite : Icons.favorite_border,
              color: isFav ? Colors.red : (isDark ? AppColors.darkTextSecondary : AppColors.textSecondary),
            ),
            onPressed: () {
              ref.read(marketplaceProvider.notifier).toggleFavorite(_item.id);
            },
          ),
          IconButton(
            icon: Icon(
              LucideIcons.share2,
              color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
              size: 20,
            ),
            onPressed: _shareListing,
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // -----------------------------------------------------------
                // 1. Hero Image / Gallery View
                // -----------------------------------------------------------
            SizedBox(
              width: double.infinity,
              height: 450,
              child: GestureDetector(
                onTap: () {
                  if (resolvedImageUrl.isNotEmpty) {
                    _showFullscreenImage(resolvedImageUrl);
                  }
                },
                child: Container(
                  width: double.infinity,
                  height: 450,
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [
                      if (resolvedImageUrl.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: resolvedImageUrl,
                          width: double.infinity,
                          height: 450,
                          fit: BoxFit.contain,
                          placeholder: (ctx, url) => const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primary,
                            ),
                          ),
                          errorWidget: (ctx, url, err) => Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.store,
                                  size: 54,
                                  color: Colors.white.withValues(alpha: 0.5),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'No Image Available',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                LucideIcons.store,
                                size: 54,
                                color: Colors.white.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'No Image Available',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.maximize2,
                                size: 12,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Tap to zoom',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_item.isSold)
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'SOLD OUT',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // -----------------------------------------------------------
            // 2. Pricing & Category Summary (With Description on Right)
            // -----------------------------------------------------------
            Container(
              color: isDark ? AppColors.darkCard : Colors.white,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          _item.category.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkSurface : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark ? AppColors.darkCardBorder : Colors.grey.shade300,
                          ),
                        ),
                        child: Text(
                          _item.condition,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.darkTextSecondary : Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 280;

                      final leftInfo = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _item.title,
                            style: TextStyle(
                              fontSize: isCompact ? 17 : 19,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            formatter.format(_item.price),
                            style: TextStyle(
                              fontSize: isCompact ? 22 : 24,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.mapPin,
                                    size: 13,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _item.location,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.clock,
                                    size: 13,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    _item.timeAgo,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      );

                      final rightDescription = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Description',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _item.description != null &&
                                    _item.description!.trim().isNotEmpty
                                ? _item.description!
                                : 'No additional specifications provided for this product.',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? AppColors.darkTextPrimary
                                  : AppColors.textPrimary,
                              height: 1.35,
                            ),
                          ),
                        ],
                      );

                      if (isCompact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            leftInfo,
                            const SizedBox(height: 10),
                            rightDescription,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: leftInfo,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: rightDescription,
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // -----------------------------------------------------------
            // 3. Seller & Merchant Profile Card (With Rating on Right)
            // -----------------------------------------------------------
            Container(
                  color: isDark ? AppColors.darkCard : Colors.white,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Seller & Business Info',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 280;

                          final sellerLeft = Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: Center(
                                  child: Text(
                                    _item.companyName.isNotEmpty
                                        ? _item.companyName[0].toUpperCase()
                                        : 'M',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            _item.companyName,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? AppColors.darkTextPrimary
                                                  : AppColors.textPrimary,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          LucideIcons.badgeCheck,
                                          size: 15,
                                          color: Colors.blue,
                                        ),
                                      ],
                                    ),
                                    if (_item.sellerName != null &&
                                        _item.sellerName!.isNotEmpty)
                                      Text(
                                        'Rep: ${_item.sellerName!}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isDark
                                              ? AppColors.darkTextSecondary
                                              : AppColors.textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    if (_item.companyGst != null &&
                                        _item.companyGst!.isNotEmpty)
                                      Text(
                                        'GSTIN: ${_item.companyGst!}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark
                                              ? AppColors.darkTextMuted
                                              : Colors.grey.shade600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );

                          final ratingRight = Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star,
                                    color: Color(0xFFFFB800),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _item.averageRating.toStringAsFixed(1),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? AppColors.darkTextPrimary
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '(${_item.ratingsCount} ratings)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              OutlinedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _isRatingExpanded = !_isRatingExpanded;
                                    if (_isRatingExpanded) {
                                      _selectedRating = _userRating;
                                    }
                                  });
                                },
                                icon: const Icon(Icons.star_outline, size: 13),
                                label: const Text(
                                  'Rate',
                                  style: TextStyle(fontSize: 11),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: isDark
                                      ? AppColors.darkTextPrimary
                                      : AppColors.textPrimary,
                                  side: BorderSide(
                                    color: isDark
                                        ? AppColors.darkCardBorder
                                        : Colors.grey.shade300,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${_item.viewsCount} views • ${_item.likesCount} buyers',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          );

                          if (isCompact) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                sellerLeft,
                                const SizedBox(height: 10),
                                ratingRight,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: sellerLeft,
                              ),
                              const SizedBox(width: 8),
                              ratingRight,
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),

            const SizedBox(height: 110), // Spacing for bottom floating bar
          ],
        ),
      ),

      // ---------------------------------------------------------------
      // Bottom Contact Buttons (Call Seller and WhatsApp)
      // ---------------------------------------------------------------
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.1),
                blurRadius: 10,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                // Call Seller Button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _makeCall(_item.phone),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(
                      LucideIcons.phone,
                      size: 16,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'Call Seller',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // WhatsApp Button
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _openWhatsApp(
                      _item.whatsapp,
                      _item.title,
                      _item.price,
                      fallbackPhone: _item.phone,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(
                      LucideIcons.messageSquare,
                      size: 16,
                      color: Colors.white,
                    ),
                    label: const Text(
                      'WhatsApp',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),

      // ---------------------------------------------------------------
      // Bottom Floating Rating Panel Overlay (Completely covers Contact Buttons)
      // ---------------------------------------------------------------
      if (_isRatingExpanded)
        Positioned(
          left: 14,
          right: 14,
          bottom: 12,
          child: SafeArea(
            top: false,
            child: TapRegion(
              onTapOutside: (_) => setState(() => _isRatingExpanded = false),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  screenWidth < 350 ? 14 : 18,
                  16,
                  screenWidth < 350 ? 14 : 18,
                  16,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF161922),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF2E3545),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 24,
                      spreadRadius: 2,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row with Close (X) icon
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Rate this Product',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _isRatingExpanded = false),
                          child: const Padding(
                            padding: EdgeInsets.all(4.0),
                            child: Icon(
                              Icons.close,
                              size: 20,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    // Five Large Selectable Yellow Stars in One Horizontal Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(5, (index) {
                        final starVal = index + 1;
                        final isFilled = starVal <= _selectedRating;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() => _selectedRating = starVal.toDouble());
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                            child: Icon(
                              isFilled ? Icons.star : Icons.star_border,
                              color: const Color(0xFFFFB800),
                              size: screenWidth < 350 ? 32 : 38,
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 20),
                    // Cancel & Submit Rating Buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _isRatingExpanded = false),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: ElevatedButton(
                            onPressed: _isSubmittingRating ? null : _submitRating,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: EdgeInsets.symmetric(
                                horizontal: screenWidth < 350 ? 14 : 22,
                                vertical: 10,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _isSubmittingRating
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Submit Rating',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
}
