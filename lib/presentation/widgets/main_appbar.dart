import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';

class MainAppbar extends StatelessWidget {
  const MainAppbar({
    required this.widget,
    super.key,
  });

  final Widget widget;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff6A359C), Color(0xff9969C7)],
              ),
            ),
            child: const Icon(
              LineIcons.play,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 5),
          const Padding(
            padding: EdgeInsets.all(4),
            child: Text(
              'Tiwee',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontSize: 21,
              ),
            ),
          ),
          const SizedBox(
            height: 35,
            child: VerticalDivider(color: Colors.grey, thickness: 1),
          ),
          Expanded(child: widget),
        ],
      ),
    );
  }
}
