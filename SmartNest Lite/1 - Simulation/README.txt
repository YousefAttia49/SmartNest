SmartNest Lite - How to run the simulation (Wokwi, free, no download)
=====================================================================

1) Open:  https://wokwi.com/projects/new/arduino-uno
2) sketch.ino tab   -> delete everything, paste the content of  sketch.ino
3) diagram.json tab -> delete everything, paste the content of  diagram.json
   (the full circuit appears with all the wires)
4) Library Manager tab -> click the blue "+" -> search "LiquidCrystal I2C" -> click it
5) Press the green Play button.

Demo during the presentation
----------------------------
- Smart Light : click the PIR sensor -> "Simulate motion"  -> white LED ON, LCD shows "Light:ON  Person"
- Smart Fan   : click the temperature sensor -> move the slider above 30 C -> relay clicks, blue "Fan" LED ON
- Fire Alarm  : move the slider above 50 C -> red LED + buzzer, LCD shows "!! FIRE ALERT !!"
- The Serial Monitor (bottom) prints every reading.

Tip: Sign in to Wokwi (free) and press SAVE to keep the project and get a share link
for the doctor.

Note: In the simulation the fan is shown as a blue LED switched by the relay module.
In real hardware the relay switches a real DC fan.

Files
-----
sketch.ino     Arduino code
diagram.json   Circuit (parts + wiring)
libraries.txt  Required library (LiquidCrystal I2C)

Pin map
-------
PIR OUT -> D2 | Relay IN -> D7 | Buzzer -> D8 | Red LED -> D12 (220 ohm)
White LED -> D13 (220 ohm) | Temp sensor OUT -> A0 | LCD SDA -> A4, SCL -> A5
