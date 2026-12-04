import 'package:material_ui/material_ui.dart';

import 'brand_assets.dart';

/// The brand header banner (navy, the R, "Rental from Sapati") on top of Log in and Create account
/// (Build 0.8). Decorative: screen readers skip it, the screen title says where the user is.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: const AspectRatio(
          aspectRatio: 1080 / 520,
          child: Image(
            image: AssetImage(BrandAssets.authHeader),
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
