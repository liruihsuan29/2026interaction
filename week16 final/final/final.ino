const int joyX = A0;
const int joyY = A1;
const int joyBtn = A2;
const int buzzer = 8;

int leds[] = {3, 4, 5, 6, 7, 9, 10, 11, 12}; 
const int ledCount = 9;

int centerX = 512;
int centerY = 512;

// 管理者模式參數（1=上, 2=下, 3=左, 4=右）
const int secretCode[8] = {1, 1, 2, 2, 3, 3, 4, 4}; // 上上下下左左右右
int codeStep = 0;
bool isAdminMode = false;
int adminCursor = 0;      // 0=怪物速度, 1=同時出現數量, 2=聲音開關
int monsterSpeed = 3;     // 1 ~ 10
int spawnDensity = 1;     // 1 ~ 3
int soundEnabled = 1;     // 1=開啟, 0=靜音

int playerHP = 9;
bool lastBtnState = HIGH;

void setup() {
  Serial.begin(9600);
  for (int i = 0; i < ledCount; i++) {
    pinMode(leds[i], OUTPUT);
  }
  pinMode(joyBtn, INPUT_PULLUP);
  pinMode(buzzer, OUTPUT);
  
  delay(200);
  centerX = analogRead(joyX);
  centerY = analogRead(joyY);
}

void loop() {
  while (Serial.available() > 0) {
    char cmd = Serial.read();
    if (cmd >= '0' && cmd <= '9') {
      playerHP = cmd - '0';
    } else if (cmd == 'H') {
      if (soundEnabled == 1) tone(buzzer, 140, 220);
    } else if (cmd == 'K') {
      if (soundEnabled == 1) tone(buzzer, 980, 60);
    } else if (cmd == 'Q') {
      // QTE 完美處決高音
      if (soundEnabled == 1) {
        tone(buzzer, 1319, 70); delay(75);
        tone(buzzer, 1760, 140);
      }
    }
  }

  if (isAdminMode) {
    handleAdminMode();
    return;
  }

  for (int i = 0; i < ledCount; i++) {
    digitalWrite(leds[i], (i < playerHP) ? HIGH : LOW);
  }

  int rawX = analogRead(joyX);
  int rawY = analogRead(joyY);

  int dir = readJoystickDirection(rawX, rawY);
  if (dir != 0) {
    checkSecretCode(dir);
  }

  // 搖桿按鈕保留為備用觸發鍵
  bool currentBtn = digitalRead(joyBtn);
  int triggerFired = 0;
  if (lastBtnState == HIGH && currentBtn == LOW) {
    triggerFired = 1;
    if (soundEnabled == 1) tone(buzzer, 420, 35);
  }
  lastBtnState = currentBtn;

  int deltaX = rawX - centerX;
  int deltaY = rawY - centerY;
  if (abs(deltaX) < 35) deltaX = 0;
  if (abs(deltaY) < 35) deltaY = 0;

  sendDataToProcessing(deltaX, deltaY, triggerFired, 0);
  delay(20);
}

int readJoystickDirection(int xVal, int yVal) {
  if (yVal < centerY - 380) return 1; // 上
  if (yVal > centerY + 380) return 2; // 下
  if (xVal < centerX - 380) return 3; // 左
  if (xVal > centerX - 380 && xVal > centerX + 380) return 4; // 右
  if (xVal > centerX + 380) return 4;
  return 0;
}

unsigned long lastDirTime = 0;
void checkSecretCode(int dir) {
  if (millis() - lastDirTime < 220) return;
  lastDirTime = millis();

  if (dir == secretCode[codeStep]) {
    codeStep++;
    if (soundEnabled == 1) tone(buzzer, 800 + codeStep * 100, 35);
    if (codeStep == 8) {
      codeStep = 0;
      isAdminMode = true;
      adminCursor = 0;
      if (soundEnabled == 1) {
        tone(buzzer, 1200, 80); delay(90);
        tone(buzzer, 1800, 150);
      }
    }
  } else {
    codeStep = (dir == secretCode[0]) ? 1 : 0;
  }
}

void handleAdminMode() {
  for (int i = 0; i < ledCount; i++) {
    int val = (adminCursor == 0) ? monsterSpeed : ((adminCursor == 1) ? spawnDensity : (soundEnabled ? 9 : 0));
    digitalWrite(leds[i], (i < val) ? HIGH : LOW);
  }

  sendDataToProcessing(0, 0, 0, 3);

  int dir = readJoystickDirection(analogRead(joyX), analogRead(joyY));
  if (dir != 0) {
    if (dir == 1) {
      adminCursor = (adminCursor + 2) % 3;
      if (soundEnabled == 1) tone(buzzer, 1000, 50);
    } else if (dir == 2) {
      adminCursor = (adminCursor + 1) % 3;
      if (soundEnabled == 1) tone(buzzer, 1000, 50);
    } else if (dir == 3) {
      if (adminCursor == 0 && monsterSpeed > 1) monsterSpeed--;
      if (adminCursor == 1 && spawnDensity > 1) spawnDensity--;
      if (adminCursor == 2) soundEnabled = 1 - soundEnabled;
      if (soundEnabled == 1) tone(buzzer, 700, 50);
    } else if (dir == 4) {
      if (adminCursor == 0 && monsterSpeed < 10) monsterSpeed++;
      if (adminCursor == 1 && spawnDensity < 3) spawnDensity++;
      if (adminCursor == 2) soundEnabled = 1 - soundEnabled;
      if (soundEnabled == 1) tone(buzzer, 1200, 50);
    }
    while (readJoystickDirection(analogRead(joyX), analogRead(joyY)) != 0) delay(20);
  }

  if (digitalRead(joyBtn) == LOW) {
    if (soundEnabled == 1) tone(buzzer, 1500, 150);
    while (digitalRead(joyBtn) == LOW) delay(20);
    isAdminMode = false;
    playerHP = 9;
    centerX = analogRead(joyX);
    centerY = analogRead(joyY);
    delay(250);
  }
  delay(30);
}

void sendDataToProcessing(int dx, int dy, int fire, int state) {
  Serial.print(dx);           Serial.print(",");
  Serial.print(dy);           Serial.print(",");
  Serial.print(fire);         Serial.print(",");
  Serial.print(state);        Serial.print(",");
  Serial.print(monsterSpeed); Serial.print(",");
  Serial.print(spawnDensity); Serial.print(",");
  Serial.print(soundEnabled); Serial.print(",");
  Serial.println(adminCursor);
}
