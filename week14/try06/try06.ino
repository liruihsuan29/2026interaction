const int joyX = A0;
const int joyY = A1;
const int joyBtn = A2;
const int buzzer = 8;

int leds[] = {3, 4, 5, 6, 7, 9, 10, 11, 12}; 
const int ledCount = 9;

int targets[3] = {4, -1, -1}; 
int virusIndex = -1;      // ★ 新增：紅色病毒陷阱位置 (-1 代表無)

int currentPos = 0;
int direction = 1;
int score = 0;
int comboCount = 0;       // 連續命中次數
int hasShield = 0;        // ★ 新增：1 = 擁有能量護盾, 0 = 無護盾
int centerX = 512;
int centerY = 512;

// 遊戲參數設定（可透過管理者模式調整）
int speedLevel = 3;       // 速度等級 1 ~ 10
int targetCount = 1;      // 黃點數量 1 ~ 3
int soundEnabled = 1;     // 聲音開關 (1=開啟, 0=靜音)
int gameSpeed = 160;

// 管理者模式與秘技偵測變數（1=上, 2=下, 3=左, 4=右）
const int secretCode[8] = {1, 1, 2, 2, 3, 3, 4, 4}; // 上上下下左左右右
int codeStep = 0;
bool isAdminMode = false;
int adminCursor = 0;      // 0=速度, 1=黃點數, 2=聲音開關

void setup() {
  Serial.begin(9600);
  for (int i = 0; i < ledCount; i++) {
    pinMode(leds[i], OUTPUT);
  }
  pinMode(joyBtn, INPUT_PULLUP);
  pinMode(buzzer, OUTPUT);
  
  randomSeed(analogRead(A5)); 
  
  delay(200);
  centerX = analogRead(joyX);
  centerY = analogRead(joyY);
  applyAdminSettings();
}

void loop() {
  if (isAdminMode) {
    handleAdminMode();
    return;
  }

  for (int i = 0; i < ledCount; i++) {
    digitalWrite(leds[i], LOW);
  }
  
  // 點亮黃色目標燈
  for (int t = 0; t < 3; t++) {
    if (targets[t] >= 0) {
      digitalWrite(leds[targets[t]], HIGH);
    }
  }
  // 如果有紅色病毒陷阱，讓該顆 LED 快速閃爍以示區別
  if (virusIndex >= 0 && (millis() / 80) % 2 == 0) {
    digitalWrite(leds[virusIndex], HIGH);
  }
  // 點亮目前跑動的光點
  digitalWrite(leds[currentPos], HIGH);

  sendDataToProcessing(0);

  int dir = readJoystickDirection();
  if (dir != 0) {
    checkSecretCode(dir);
    while (readJoystickDirection() != 0) {
      delay(20);
    }
  }

  if (digitalRead(joyBtn) == LOW) {
    checkHit();
    while (digitalRead(joyBtn) == LOW) {
      delay(20);
    }
    delay(150);
  }

  currentPos += direction;
  if (currentPos >= ledCount - 1 || currentPos <= 0) {
    direction = -direction;
  }

  delay(gameSpeed);
}

int readJoystickDirection() {
  int xVal = analogRead(joyX);
  int yVal = analogRead(joyY);
  
  if (yVal < centerY - 320) return 1; // 上
  if (yVal > centerY + 320) return 2; // 下
  if (xVal < centerX - 320) return 3; // 左
  if (xVal > centerX + 320) return 4; // 右
  return 0;
}

void checkSecretCode(int dir) {
  if (dir == secretCode[codeStep]) {
    codeStep++;
    if (soundEnabled == 1) tone(buzzer, 800 + codeStep * 100, 40);
    if (codeStep == 8) {
      codeStep = 0;
      isAdminMode = true;
      adminCursor = 0;
      generateStageNodes(targetCount, false);
      if (soundEnabled == 1) playAdminEnterSound();
    }
  } else {
    codeStep = (dir == secretCode[0]) ? 1 : 0;
  }
}

void handleAdminMode() {
  for (int i = 0; i < ledCount; i++) {
    int val = (adminCursor == 0) ? speedLevel : ((adminCursor == 1) ? targetCount : (soundEnabled ? 9 : 0));
    digitalWrite(leds[i], (i < val) ? HIGH : LOW);
  }

  sendDataToProcessing(3);

  int dir = readJoystickDirection();
  if (dir != 0) {
    if (dir == 1) {
      adminCursor = (adminCursor + 2) % 3;
      if (soundEnabled == 1) tone(buzzer, 1000, 50);
    } else if (dir == 2) {
      adminCursor = (adminCursor + 1) % 3;
      if (soundEnabled == 1) tone(buzzer, 1000, 50);
    } else if (dir == 3) {
      if (adminCursor == 0 && speedLevel > 1) speedLevel--;
      if (adminCursor == 1 && targetCount > 1) {
        targetCount--;
        generateStageNodes(targetCount, false);
      }
      if (adminCursor == 2) soundEnabled = 1 - soundEnabled;
      if (soundEnabled == 1) tone(buzzer, 700, 50);
    } else if (dir == 4) {
      if (adminCursor == 0 && speedLevel < 10) speedLevel++;
      if (adminCursor == 1 && targetCount < 3) {
        targetCount++;
        generateStageNodes(targetCount, false);
      }
      if (adminCursor == 2) soundEnabled = 1 - soundEnabled;
      if (soundEnabled == 1) tone(buzzer, 1200, 50);
    }
    while (readJoystickDirection() != 0) delay(20);
  }

  if (digitalRead(joyBtn) == LOW) {
    if (soundEnabled == 1) tone(buzzer, 1500, 150);
    while (digitalRead(joyBtn) == LOW) delay(20);
    isAdminMode = false;
    score = 0;
    comboCount = 0;
    hasShield = 0;
    currentPos = 0;
    direction = 1;
    applyAdminSettings();
    delay(300);
  }
  delay(50);
}

void applyAdminSettings() {
  gameSpeed = map(speedLevel, 1, 10, 220, 40);
  generateStageNodes(targetCount, false);
}

// 產生關卡目標黃點（1~3 個）以及高階關卡的紅色病毒陷阱（1 個）
void generateStageNodes(int count, bool spawnVirus) {
  for (int i = 0; i < 3; i++) targets[i] = -1;
  virusIndex = -1;

  for (int i = 0; i < count; i++) {
    int candidate;
    bool duplicate;
    do {
      candidate = random(0, ledCount);
      duplicate = false;
      for (int j = 0; j < i; j++) {
        if (targets[j] == candidate) duplicate = true;
      }
    } while (duplicate);
    targets[i] = candidate;
  }

  // Level 3 以上（score >= 4）生成 1 顆不重疊的紅色病毒陷阱
  if (spawnVirus) {
    int candidate;
    bool duplicate;
    do {
      candidate = random(0, ledCount);
      duplicate = false;
      for (int j = 0; j < count; j++) {
        if (targets[j] == candidate) duplicate = true;
      }
    } while (duplicate);
    virusIndex = candidate;
  }
}

void checkHit() {
  // 1. 先檢查是否踩到「紅色病毒陷阱」
  bool hitVirus = (virusIndex >= 0 && currentPos == virusIndex);

  // 2. 檢查是否命中黃色目標點
  int hitIndex = -1;
  if (!hitVirus) {
    for (int i = 0; i < 3; i++) {
      if (targets[i] >= 0 && currentPos == targets[i]) {
        hitIndex = i;
        break;
      }
    }
  }

  if (hitIndex != -1) {
    // 【命中黃色目標！】
    targets[hitIndex] = -1;
    int remaining = 0;
    for (int i = 0; i < 3; i++) {
      if (targets[i] >= 0) remaining++;
    }

    if (remaining > 0) {
      sendDataToProcessing(1);
      if (soundEnabled == 1) {
        tone(buzzer, 1319, 100);
        delay(110);
      }
    } else {
      // 場上黃點全部消除，正式過關！
      score++;
      comboCount++;
      
      // 連續 3 次零失誤過關，啟動「全息能量護盾」！
      if (comboCount >= 3 && hasShield == 0) {
        hasShield = 1;
        if (soundEnabled == 1) {
          tone(buzzer, 1568, 90); delay(95);
          tone(buzzer, 2093, 180); delay(185);
        }
      }

      // ★ 判斷是否達成 10 層破關大結局 (state = 5) ★
      if (score >= 10) {
        sendDataToProcessing(5);
        if (soundEnabled == 1) playLevelUpMelody();
        delay(4500); // 留時間讓 Processing 播放破關結局畫面
        // 重置新一輪挑戰
        score = 0;
        comboCount = 0;
        hasShield = 0;
        currentPos = 0;
        direction = 1;
        applyAdminSettings();
        return;
      }

      sendDataToProcessing(1);
      if (soundEnabled == 1) {
        if (score % 2 == 0 && score <= 8) {
          playLevelUpMelody();
        } else {
          tone(buzzer, 988, 80);
          delay(85);
          tone(buzzer, 1319, 220);
          delay(220);
        }
      }

      int nextTargets = targetCount;
      if (score >= 4 && nextTargets < 2) nextTargets = 2;
      bool enableVirus = (score >= 4); // 第 3 關（4分）起出現紅色病毒陷阱
      generateStageNodes(nextTargets, enableVirus);

      if (gameSpeed > 35) gameSpeed -= 10;
    }
  } else {
    // 【失誤或踩到紅色病毒！】
    comboCount = 0;

    // ★ 若身上有「能量護盾」，護盾抵銷失誤（state = 4），不扣分重來！ ★
    if (hasShield == 1) {
      hasShield = 0;
      sendDataToProcessing(4); // 狀態 4 代表「護盾碎裂抵銷失誤」
      if (soundEnabled == 1) {
        tone(buzzer, 600, 120); delay(130);
        tone(buzzer, 350, 220); delay(230);
      }
      delay(400);
      return;
    }

    // 沒有護盾：正式失敗！
    sendDataToProcessing(2);
    if (soundEnabled == 1) tone(buzzer, 200, 500);
    for (int k = 0; k < 2; k++) {
      for (int i = 0; i < ledCount; i++) digitalWrite(leds[i], HIGH);
      delay(200);
      for (int i = 0; i < ledCount; i++) digitalWrite(leds[i], LOW);
      delay(200);
    }
    for (int i = 0; i < ledCount; i++) {
      digitalWrite(leds[i], (i < score) ? HIGH : LOW);
    }
    delay(1500);
    
    score = 0;
    currentPos = 0;
    direction = 1;
    applyAdminSettings();
    centerX = analogRead(joyX);
    centerY = analogRead(joyY);
  }
}

void playLevelUpMelody() {
  int melody[] = {392, 523, 659, 784, 1047, 1319, 1568, 1319};
  int duration[] = {90, 90, 90, 90, 90, 90, 240, 320};
  for (int i = 0; i < 8; i++) {
    tone(buzzer, melody[i], duration[i]);
    delay(duration[i] * 1.15);
  }
  noTone(buzzer);
}

void playAdminEnterSound() {
  tone(buzzer, 1047, 80); delay(90);
  tone(buzzer, 1319, 80); delay(90);
  tone(buzzer, 1568, 80); delay(90);
  tone(buzzer, 2093, 180); delay(200);
}

// 傳送 12 個數值：位置, 分數, 狀態, 目標1, 目標2, 目標3, 速度, 游標, 黃點數, 聲音, 病毒位置, 護盾狀態
void sendDataToProcessing(int state) {
  Serial.print(currentPos);   Serial.print(",");
  Serial.print(score);        Serial.print(",");
  Serial.print(state);        Serial.print(",");
  Serial.print(targets[0]);   Serial.print(",");
  Serial.print(targets[1]);   Serial.print(",");
  Serial.print(targets[2]);   Serial.print(",");
  Serial.print(speedLevel);   Serial.print(",");
  Serial.print(adminCursor);  Serial.print(",");
  Serial.print(targetCount);  Serial.print(",");
  Serial.print(soundEnabled); Serial.print(",");
  Serial.print(virusIndex);   Serial.print(",");
  Serial.println(hasShield);
}
