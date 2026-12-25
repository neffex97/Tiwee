import 'package:flutter/material.dart';

/// The round violet app mark: a camera made of a rounded body and a dimmer
/// lens bar, over a soft glow.
class AppLogo extends StatelessWidget {
  const AppLogo({required this.size, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff8B46EA), Color(0xffAB6DF4)],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x598B46EA),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: size * 0.29,
            height: size * 0.32,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(size * 0.09),
            ),
          ),
          SizedBox(width: size * 0.04),
          Container(
            width: size * 0.09,
            height: size * 0.2,
            decoration: BoxDecoration(
              color: Colors.white60,
              borderRadius: BorderRadius.circular(size * 0.05),
            ),
          ),
        ],
      ),
    );
  }
}
