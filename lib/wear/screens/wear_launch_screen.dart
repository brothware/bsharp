import 'package:flutter/material.dart';

class WearLaunchScreen extends StatelessWidget {
  const WearLaunchScreen({super.key});

  static const double iconSizeDp = 48;

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Colors.black,
      child: Center(
        child: Image(
          image: AssetImage('assets/wear_launch_icon.png'),
          width: iconSizeDp,
          height: iconSizeDp,
        ),
      ),
    );
  }
}
