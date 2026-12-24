/*
  SmartNest Lite - IoT version (Arduino Uno + laptop gateway over USB)
  IoT in Mobile - Team Project

  The room logic runs on the Arduino, so it keeps working without the laptop.
  The gateway reads one JSON line per second and sends commands back.

  Commands (one per line, 9600 baud):
    L:A  L:1  L:0    light  auto / on / off
    F:A  F:1  F:0    fan    auto / on / off
    T:30             fan turns on above this temperature   (10 to 45)
    A:50             fire alarm above this temperature     (35 to 90)
*/

#include <Wire.h>
#include "LiquidCrystal_I2C.h"   // library files are next to this sketch

LiquidCrystal_I2C lcd(0x27, 16, 2);

// ---------- Pins ----------
const int PIR_PIN    = 2;  // motion sensor input
const int FAN_RELAY  = 7;  // relay that switches the fan
const int BUZZER_PIN = 8;  // alarm sound
const int ALARM_LED  = 12;  // red alarm LED
const int LIGHT_LED  = 13;  // white room light LED
const int TEMP_PIN   = A0;  // temperature sensor (analog)

// Fan wire is on the relay's NC screw: relay OFF -> fan ON
const bool FAN_ON_LEVEL = LOW;

// ---------- NTC sensor: 5V -> fixed resistor -> A0 -> NTC -> GND ----------
const float R_FIXED     = 220.0;    // change to 10000.0 after fitting a 10K resistor
const float R_NTC25     = 10000.0;
const float BETA        = 3950.0;
const float TEMP_OFFSET = 0.0;      // real room temperature minus displayed temperature

// ---------- Settings (changed by commands) ----------
float fanTemp   = 30.0;  // fan limit, the app can change it
float fireTemp  = 50.0;  // alarm limit, the app can change it
char  lightMode = 'A';              // 'A' auto, '1' on, '0' off
char  fanMode   = 'A';  // same three modes for the fan

// ---------- State ----------
float temp = 25.0;
bool  firstReading = true;
bool  motion = false, lightOn = false, fanOn = false, fire = false;
bool  autoFan = false;
char  cmd[16];
byte  cmdLen = 0;
unsigned long lastRead = 0, lastReport = 0;

float readTemperature() {
  long sum = 0;
  for (int i = 0; i < 20; i++) { sum += analogRead(TEMP_PIN); delay(2); }  // read the sensor 20 times to reduce noise
  float raw = constrain(sum / 20.0, 1.0, 1022.0);
  float rNtc = R_FIXED * raw / (1023.0 - raw);  // sensor resistance from the voltage
  return 1.0 / (log(rNtc / R_NTC25) / BETA + 1.0 / 298.15) - 273.15 + TEMP_OFFSET;  // resistance -> degrees C (Beta equation)
}

void printLine(int row, String text) {
  while (text.length() < 16) text += ' ';
  lcd.setCursor(0, row);
  lcd.print(text.substring(0, 16));
}

void runCommand() {  // [LINK] execute a command that came from the app
  bool ok = false;
  if (cmdLen >= 3 && cmd[1] == ':') {
    char mode = cmd[2];
    bool validMode = cmdLen == 3 && (mode == 'A' || mode == '1' || mode == '0');
    float value = atof(cmd + 2);
    if (cmd[0] == 'L' && validMode) { lightMode = mode; ok = true; }  // [LINK] L:1 / L:0 / L:A = light on / off / auto
    if (cmd[0] == 'F' && validMode) { fanMode = mode; ok = true; }  // [LINK] F:1 / F:0 / F:A = fan on / off / auto
    if (cmd[0] == 'T' && value >= 10 && value <= 45) { fanTemp = value; ok = true; }  // [LINK] T:30 = new fan limit
    if (cmd[0] == 'A' && value >= 35 && value <= 90) { fireTemp = value; ok = true; }  // [LINK] A:50 = new alarm limit
  }
  Serial.print(ok ? F("OK ") : F("ERR "));  // [LINK] reply OK or ERR to the gateway
  Serial.println(cmd);
}

void readCommands() {  // [LINK] receive commands from the gateway
  while (Serial.available()) {  // [LINK] is there data waiting on the USB?
    char c = Serial.read();  // [LINK] read one character from the USB
    if (c == '\n' || c == '\r') {
      if (cmdLen > 0) { cmd[cmdLen] = 0; runCommand(); }  // end of line = full command, run it
      cmdLen = 0;
    } else if (cmdLen < sizeof(cmd) - 1) {
      cmd[cmdLen++] = c;
    }
  }
}

void updateRoom() {
  float t = readTemperature();
  temp = firstReading ? t : temp + 0.3 * (t - temp);   // smooth the jitter
  firstReading = false;
  motion = digitalRead(PIR_PIN) == HIGH;  // read the motion sensor

  // 1 degree gap between ON and OFF stops the relay from clicking repeatedly
  if (temp > fanTemp) autoFan = true;  // hot: fan ON
  else if (temp < fanTemp - 1.0) autoFan = false;
  if (temp > fireTemp) fire = true;  // too hot: alarm ON
  else if (temp < fireTemp - 1.0) fire = false;

  lightOn = lightMode == 'A' ? motion  : lightMode == '1';  // auto = follow motion, otherwise follow the app
  fanOn   = fanMode   == 'A' ? autoFan : fanMode == '1';  // auto = follow temperature, otherwise follow the app

  digitalWrite(LIGHT_LED, lightOn ? HIGH : LOW);  // switch the light
  digitalWrite(FAN_RELAY, fanOn ? FAN_ON_LEVEL : !FAN_ON_LEVEL);  // switch the fan
  digitalWrite(ALARM_LED, fire ? HIGH : LOW);  // switch the alarm LED
  if (fire) tone(BUZZER_PIN, 1000);
  else      noTone(BUZZER_PIN);

  printLine(0, "T:" + String(temp, 1) + "C Fan:" + (fanOn ? "ON" : "OFF"));
  if (fire) printLine(1, F("!! FIRE ALERT !!"));
  else      printLine(1, String(lightOn ? "Light:ON  " : "Light:OFF ") + (motion ? "Person" : "Empty"));
}

void report() {  // [LINK] send the readings to the gateway as one JSON line
  Serial.print(F("{\"temp\":"));        Serial.print(temp, 1);  // {"temp":27.1
  Serial.print(F(",\"motion\":"));      Serial.print(motion);
  Serial.print(F(",\"light\":"));       Serial.print(lightOn);
  Serial.print(F(",\"fan\":"));         Serial.print(fanOn);
  Serial.print(F(",\"alarm\":"));       Serial.print(fire);
  Serial.print(F(",\"lightMode\":\"")); Serial.print(lightMode);
  Serial.print(F("\",\"fanMode\":\"")); Serial.print(fanMode);
  Serial.print(F("\",\"fanTemp\":"));   Serial.print(fanTemp, 1);
  Serial.print(F(",\"fireTemp\":"));    Serial.print(fireTemp, 1);
  Serial.println('}');  // [LINK] end of the JSON line
}

void setup() {
  digitalWrite(FAN_RELAY, !FAN_ON_LEVEL);   // fan OFF at start
  pinMode(FAN_RELAY, OUTPUT);
  pinMode(PIR_PIN, INPUT);
  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(ALARM_LED, OUTPUT);
  pinMode(LIGHT_LED, OUTPUT);

  Serial.begin(9600);  // [LINK] open the USB serial connection, same speed as gateway.py
  lcd.init();
  lcd.backlight();
  printLine(0, F(" SmartNest Lite"));
  printLine(1, F("  Starting..."));
  delay(1500);
}

void loop() {
  readCommands();  // [LINK] check for new commands all the time
  unsigned long now = millis();
  if (now - lastRead >= 300)    { lastRead = now;   updateRoom(); }  // every 0.3 s: read sensors and switch devices
  if (now - lastReport >= 1000) { lastReport = now; report(); }  // [LINK] every 1 s: send readings to the gateway
}
