import processing.serial.*;
import javax.sound.sampled.*;
import java.util.ArrayList;

String myComPort = "COM3";

Serial myPort;
float joyDX = 0;
float joyDY = 0;
boolean joyBtnTriggered = false;
boolean joyBtnHeld = false;
int hwSysState = 0;
int hwParam1 = 5;
int hwParam2 = 1;
boolean hwSoundOn = true;
int hwAdminCursor = 0;
String statusMsg = "";

// 搖桿防漂移與選單冷卻設定
int joyDeadzone = 80;
int menuThreshold = 380;
int menuCooldown = 0;

// 0=主選單, 1=3D戰鬥中, 2=自定義系統, 3=戰敗結算, 4=暫停選單, 5=章節轉場, 6=通關勝利
int gameScreen = 0;
int menuCursor = 0;
int customCursor = 0;
int pauseCursor = 0;
boolean slaughterMode = false;

// 故事章節與場景系統 (0=地下停車場, 1=生化實驗室, 2=核心反應爐, 3=BOSS母體巢穴)
int currentChapter = 0;
int transitionTimer = 0;
String[] chapterTitles = {
  "CHAPTER 1 // 封鎖區：地下停車場",
  "CHAPTER 2 // 外洩：生化實驗室",
  "CHAPTER 3 // 熔毀：核心反應爐",
  "FINAL BOSS // 異形母體巢穴"
};
String[] chapterSubtitles = {
  "「最後一道求救訊號，就從這裡傳出來……」",
  "「培養槽全部破裂了……牠們不是外星生物，是實驗體！」",
  "「反應爐過熱！守住這裡直到撤離艦抵達！」",
  "「警告！偵測到超巨大生命反應：NEMESIS 降臨！」"
};
color[] chapterFogColors = {
  color(6, 9, 14),
  color(5, 16, 12),
  color(18, 6, 8),
  color(14, 4, 18)
};
color[] chapterFloorColors = {
  color(36, 40, 48),
  color(24, 42, 34),
  color(44, 24, 26),
  color(34, 18, 42)
};
color[] chapterAccentColors = {
  color(90, 200, 255),
  color(80, 255, 140),
  color(255, 75, 70),
  color(255, 50, 210)
};

// 自定義參數
float customLightAngle = 0.72;
int customThemeIdx = 0;
color[] themeColors = {
  color(255, 240, 200),
  color(90, 225, 255),
  color(255, 80, 80),
  color(95, 255, 130)
};
String[] themeNames = {
  "戰術暖白光 (TACTICAL WHITE)",
  "賽博冰藍 (CYBER CYAN)",
  "猩紅警戒 (CRIMSON RED)",
  "夜視幽綠 (NIGHT-OPS GREEN)"
};
int customSpawnRate = 3;
boolean bgmEnabled = true;
boolean sfxEnabled = true;

// 選單背景動畫粒子
float[] menuParticleX = new float[55];
float[] menuParticleY = new float[55];
float[] menuParticleSpd = new float[55];
float[] menuParticleSize = new float[55];
float[] btnSlide = {0, 0, 0, 0};

// 槍枝系統
int currentWeapon = 0;
String[] weaponNames = {
  "MK-IV PULSE RIFLE",
  "M870 HELLFIRE SHOTGUN",
  "VULCAN PLASMA MINIGUN"
};
int[] weaponFireDelay = {8, 26, 4};
float[] weaponRecoil = {6.0, 18.0, 4.0};
int fireCooldown = 0;
int muzzleFlashTimer = 0;
float gunKickZ = 0;

// 第一人稱 3D 玩家攝影機
float playerX = 0, playerZ = 0;
float playerYaw = 0;
float playerHP = 100, playerMaxHP = 100;
int killCount = 0;
int comboCount = 0;
int comboTimer = 0;
int waveNumber = 1;
float screenShake = 0;
int damageFlash = 0;
boolean lowHpWarned = false;
boolean overdriveWarned = false;

// BOSS 狀態
boolean bossActive = false;
Boss3D activeBoss = null;

// 黃點 QTE 爆擊玩法變數
float qteCursor = 0;
float qteDir = 1;
float qteSpeed = 0.018;
float qteYellowPos = 0.72;
int critFlash = 0;

// 無線電台詞系統
String activeSpeaker = "";
String activeDialogue = "";
int dialogueTimer = 0;
int dialogueCharCount = 0;
color speakerColor = color(90, 225, 255);

ArrayList<Bullet3D> bullets = new ArrayList<Bullet3D>();
ArrayList<Monster3D> monsters = new ArrayList<Monster3D>();
ArrayList<Particle3D> particles = new ArrayList<Particle3D>();
ArrayList<PVector> pillars = new ArrayList<PVector>();
ArrayList<PVector> ambientDust = new ArrayList<PVector>();

volatile boolean audioRunning = true;
volatile int soundEventTrigger = 0;

PFont uiFont;

void setup() {
  fullScreen(P3D);
  smooth(4);
  uiFont = createFont("Microsoft JhengHei Bold", 24);
  textFont(uiFont);

  for (int x = -1200; x <= 1200; x += 600) {
    for (int z = -1200; z <= 1200; z += 600) {
      if (abs(x) > 200 || abs(z) > 200) {
        pillars.add(new PVector(x, 0, z));
      }
    }
  }

  for (int i = 0; i < 65; i++) {
    ambientDust.add(new PVector(random(-1600, 1600), random(-260, -15), random(-1600, 1600)));
  }

  for (int i = 0; i < menuParticleX.length; i++) {
    menuParticleX[i] = random(width);
    menuParticleY[i] = random(height);
    menuParticleSpd[i] = random(0.4, 1.8);
    menuParticleSize[i] = random(2, 5.5);
  }

  startCombatAudioEngine();

  try {
    myPort = new Serial(this, myComPort, 9600);
    myPort.bufferUntil('\n');
    statusMsg = "硬體連線正常 // " + myComPort;
  } catch (Exception e) {
    statusMsg = "鍵鼠操作模式 // WASD 移動 ・ 滑鼠瞄準 ・ [Q] 換槍 ・ [P] 暫停 ・ [B] BOSS";
  }

  resetMatch(false);
  gameScreen = 0;
}

void triggerDialogue(String speaker, String line, color col, int duration) {
  activeSpeaker = speaker;
  activeDialogue = line;
  speakerColor = col;
  dialogueTimer = duration;
  dialogueCharCount = 0;
}

void startChapter(int chap) {
  currentChapter = constrain(chap, 0, 3);
  transitionTimer = 115;
  gameScreen = 5;
  bullets.clear();
  monsters.clear();
  bossActive = false;
  activeBoss = null;

  if (currentChapter == 3) {
    bossActive = true;
    float bx = constrain(playerX + sin(playerYaw) * 900, -1400, 1400);
    float bz = constrain(playerZ + cos(playerYaw) * 900, -1400, 1400);
    activeBoss = new Boss3D(bx, bz);
    spawnMonsterWave(3);
  } else {
    spawnMonsterWave(slaughterMode ? 10 : 5 + currentChapter * 2);
  }
}

void resetMatch(boolean isSlaughter) {
  slaughterMode = isSlaughter;
  playerX = 0;
  playerZ = 0;
  playerYaw = 0;
  playerHP = playerMaxHP = 100;
  killCount = 0;
  comboCount = 0;
  comboTimer = 0;
  waveNumber = 1;
  currentChapter = 0;
  bossActive = false;
  activeBoss = null;
  lowHpWarned = false;
  overdriveWarned = false;
  qteCursor = 0;
  qteYellowPos = 0.72;
  critFlash = 0;
  bullets.clear();
  monsters.clear();
  particles.clear();
  spawnMonsterWave(slaughterMode ? 10 : 5);
}

void draw() {
  if (menuCooldown > 0) menuCooldown--;

  if (gameScreen == 0) {
    switchTo2D();
    drawMainMenu();
    return;
  } else if (gameScreen == 2) {
    switchTo2D();
    drawCustomMenu();
    return;
  } else if (gameScreen == 3) {
    switchTo2D();
    drawGameOverScreen();
    return;
  } else if (gameScreen == 4) {
    render3DScene();
    switchTo2D();
    drawPauseMenu();
    return;
  } else if (gameScreen == 5) {
    switchTo2D();
    drawChapterTransition();
    return;
  } else if (gameScreen == 6) {
    switchTo2D();
    drawVictoryScreen();
    return;
  }

  updatePlayerAndWeapons();
  updateMonstersAndSpawns();
  updateBulletsAndParticles();

  render3DScene();

  switchTo2D();
  if (critFlash > 0) {
    fill(255, 220, 60, critFlash * 6);
    noStroke();
    rect(0, 0, width, height);
  }
  if (damageFlash > 0) {
    damageFlash--;
    fill(200, 15, 20, damageFlash * 8);
    noStroke();
    rect(0, 0, width, height);
  }
  drawCombatHUD();
  drawYellowDotQTEBar();
  drawRadioDialogueBox();
}

void drawChapterTransition() {
  transitionTimer--;
  background(chapterFogColors[currentChapter]);
  textAlign(CENTER);

  fill(chapterAccentColors[currentChapter]);
  textSize(42);
  text(chapterTitles[currentChapter], width / 2.0, height * 0.44);

  fill(220, 230, 240);
  textSize(22);
  text(chapterSubtitles[currentChapter], width / 2.0, height * 0.54);

  if (transitionTimer <= 0) {
    gameScreen = 1;
    if (currentChapter == 0) {
      triggerDialogue("HQ 指揮官", "這裡是第七地下設施。抓住【黃點】開火打出 2.2 倍爆擊！", chapterAccentColors[0], 220);
    } else if (currentChapter == 1) {
      triggerDialogue("突擊兵", "生化培養槽全破了……出現了浮游體和生化蜘蛛，小心！", chapterAccentColors[1], 220);
    } else if (currentChapter == 2) {
      triggerDialogue("系統警報", "反應爐核心過熱熔毀！撐住，後方偵測到巨型反應！", chapterAccentColors[2], 240);
    } else {
      triggerDialogue("突擊兵", "那是什麼鬼東西……NEMESIS 異形母體！全部火力集中射擊核心！", chapterAccentColors[3], 260);
    }
  }
}

void switchTo2D() {
  hint(DISABLE_DEPTH_TEST);
  ortho();
  camera();
  noLights();
}

// =========================================================================
// ★ 精緻動態背景動畫（流動網格 + 雷達掃描 + 漂浮光粒 + 掃描線） ★
// =========================================================================
void drawAnimatedMenuBackground(color accent) {
  background(5, 8, 14);

  // 1. 底部 3D 透視感流動網格
  float horizonY = height * 0.52;
  stroke(red(accent), green(accent), blue(accent), 42);
  strokeWeight(1.2);
  for (int i = -14; i <= 14; i++) {
    float topX = width / 2.0 + i * 55;
    float botX = width / 2.0 + i * 240;
    line(topX, horizonY, botX, height);
  }
  float scroll = (frameCount * 1.4) % 80;
  for (int r = 0; r < 10; r++) {
    float p = (r * 80 + scroll) / 800.0;
    float y = horizonY + pow(p, 1.8) * (height - horizonY);
    stroke(red(accent), green(accent), blue(accent), p * 95);
    line(0, y, width, y);
  }

  // 2. 右側大型旋轉戰術雷達圈
  float rx = width * 0.72;
  float ry = height * 0.48;
  noFill();
  stroke(red(accent), green(accent), blue(accent), 35);
  strokeWeight(2);
  ellipse(rx, ry, 520, 520);
  ellipse(rx, ry, 360, 360);
  ellipse(rx, ry, 200, 200);

  pushMatrix();
  translate(rx, ry);
  rotate(frameCount * 0.015);
  stroke(red(accent), green(accent), blue(accent), 115);
  strokeWeight(2.5);
  line(0, 0, 260, 0);
  arc(0, 0, 520, 520, -0.35, 0);
  rotate(-frameCount * 0.028);
  stroke(red(accent), green(accent), blue(accent), 55);
  arc(0, 0, 410, 410, 0, 1.2);
  arc(0, 0, 410, 410, PI, PI + 1.2);
  popMatrix();

  // 3. 漂浮微光粒子
  noStroke();
  for (int i = 0; i < menuParticleX.length; i++) {
    menuParticleY[i] -= menuParticleSpd[i];
    if (menuParticleY[i] < -10) {
      menuParticleY[i] = height + 10;
      menuParticleX[i] = random(width);
    }
    fill(red(accent), green(accent), blue(accent), 90 + sin(frameCount * 0.08 + i) * 55);
    ellipse(menuParticleX[i], menuParticleY[i], menuParticleSize[i], menuParticleSize[i]);
  }

  // 4. 極細微監視器水平掃描線質感
  stroke(0, 0, 0, 55);
  strokeWeight(1);
  for (int y = 0; y < height; y += 4) {
    line(0, y, width, y);
  }
}

void drawMainMenu() {
  color ac = themeColors[customThemeIdx];
  drawAnimatedMenuBackground(ac);

  // 左上角戰術標題與狀態
  textAlign(LEFT);
  float leftX = width * 0.09;
  float titleY = height * 0.24;

  // 副標識別碼
  fill(red(ac), green(ac), blue(ac), 185);
  textSize(16);
  text("SECTOR-07 // TACTICAL COMBAT INTERFACE v3.4", leftX, titleY - 56);

  // 發光主標題（微故障脈衝）
  float glitch = (random(100) < 3) ? random(-3, 3) : 0;
  fill(red(ac), green(ac), blue(ac), 55);
  textSize(68);
  text("DARK SECTOR 3D", leftX + 4 + glitch, titleY + 3);
  fill(245, 250, 255);
  text("DARK SECTOR 3D", leftX + glitch, titleY);

  fill(ac);
  textSize(24);
  text("深 淵 封 鎖 區 ： 異 形 清 剿 行 動", leftX, titleY + 42);

  // 狀態提示列
  fill(170, 190, 210, 200);
  textSize(16);
  text(statusMsg, leftX, height * 0.88);

  // 全新命名的戰術選項與任務簡述
  String[] items = {
    "行動代號：深淵突破",
    "殲滅演習：無盡狂潮",
    "裝備校準：戰術終端",
    "切斷連線：撤離系統"
  };
  String[] descs = {
    "三章節劇情推進 ・ 迎戰最終異形母體 NEMESIS",
    "無限刷怪生存測試 ・ 挑戰最高連殺 COMBO",
    "調整手電筒廣角・主題色系・刷怪密度與音效",
    "關閉終端連線並退出模擬程序"
  };

  if (menuCooldown == 0) {
    if (joyDY < -menuThreshold) { menuCursor = (menuCursor + 3) % 4; menuCooldown = 14; soundEventTrigger = 5; }
    else if (joyDY > menuThreshold) { menuCursor = (menuCursor + 1) % 4; menuCooldown = 14; soundEventTrigger = 5; }
  }

  for (int i = 0; i < items.length; i++) {
    float by = height * 0.43 + i * 92;
    float bw = 490;
    float bh = 72;
    if (mouseX > leftX && mouseX < leftX + bw + 40 && mouseY > by && mouseY < by + bh) menuCursor = i;
    boolean sel = (menuCursor == i);

    // 滑動補間動畫
    btnSlide[i] = lerp(btnSlide[i], sel ? 26 : 0, 0.22);
    float bx = leftX + btnSlide[i];

    // 毛玻璃按鈕主體
    fill(sel ? color(22, 36, 52, 225) : color(12, 18, 28, 175));
    stroke(sel ? ac : color(65, 85, 105, 140));
    strokeWeight(sel ? 2.5 : 1);
    rect(bx, by, bw, bh, 8);

    // 左側發光導引條
    if (sel) {
      noStroke();
      fill(ac);
      rect(bx, by, 7, bh, 3);
    }

    textAlign(LEFT);
    fill(sel ? ac : color(205, 218, 230));
    textSize(24);
    text("0" + (i + 1) + "  |  " + items[i], bx + 26, by + 32);

    fill(sel ? color(210, 225, 240) : color(125, 145, 165));
    textSize(14);
    text(descs[i], bx + 28, by + 56);
  }

  if (joyBtnTriggered) {
    joyBtnTriggered = false;
    executeMenuSelection();
  }
}

void executeMenuSelection() {
  soundEventTrigger = 5;
  if (menuCursor == 0) { resetMatch(false); startChapter(0); }
  else if (menuCursor == 1) { resetMatch(true); gameScreen = 1; triggerDialogue("HQ 指揮官", "殲滅演習啟動！盡情轟殺吧！", color(255, 180, 50), 180); }
  else if (menuCursor == 2) { gameScreen = 2; }
  else if (menuCursor == 3) { exit(); }
}

void drawCustomMenu() {
  color ac = themeColors[customThemeIdx];
  drawAnimatedMenuBackground(ac);

  float pw = width * 0.66;
  float ph = height * 0.68;
  float px = (width - pw) / 2.0;
  float py = (height - ph) / 2.0;

  fill(12, 18, 28, 230);
  stroke(ac);
  strokeWeight(2.5);
  rect(px, py, pw, ph, 14);

  textAlign(CENTER);
  fill(ac);
  textSize(34);
  text("裝備校準 // 戰術終端設定", width / 2.0, py + 70);

  if (menuCooldown == 0) {
    if (joyDY < -menuThreshold) { customCursor = (customCursor + 4) % 5; menuCooldown = 14; soundEventTrigger = 5; }
    else if (joyDY > menuThreshold) { customCursor = (customCursor + 1) % 5; menuCooldown = 14; soundEventTrigger = 5; }
    if (joyDX < -menuThreshold) { adjustCustomOption(-1); menuCooldown = 14; }
    else if (joyDX > menuThreshold) { adjustCustomOption(1); menuCooldown = 14; }
  }

  String[] labels = {
    "戰術手電筒廣角   :   <  " + int(degrees(customLightAngle * 2)) + "°  >",
    "頭盔顯示器色系   :   <  " + themeNames[customThemeIdx] + "  >",
    "異形增援頻率     :   <  " + customSpawnRate + "x  >",
    "戰術環境音 BGM   :   <  " + (bgmEnabled ? "開啟" : "靜音") + "  >",
    "確認設定並返回總部"
  };

  for (int i = 0; i < labels.length; i++) {
    float y = py + 150 + i * 68;
    boolean sel = (customCursor == i);
    if (sel) {
      fill(24, 38, 54, 210);
      stroke(ac);
      strokeWeight(1.5);
      rect(px + 70, y - 34, pw - 140, 50, 8);
    }
    fill(sel ? ac : color(185, 200, 215));
    textSize(22);
    text(labels[i], width / 2.0, y);
  }

  if (joyBtnTriggered) {
    joyBtnTriggered = false;
    if (customCursor == 4) gameScreen = 0;
    else adjustCustomOption(1);
  }
}

void adjustCustomOption(int dir) {
  soundEventTrigger = 5;
  if (customCursor == 0) customLightAngle = constrain(customLightAngle + dir * 0.08, 0.38, 1.15);
  if (customCursor == 1) customThemeIdx = (customThemeIdx + dir + 4) % 4;
  if (customCursor == 2) customSpawnRate = constrain(customSpawnRate + dir, 1, 5);
  if (customCursor == 3) bgmEnabled = !bgmEnabled;
}

void drawPauseMenu() {
  color ac = themeColors[customThemeIdx];
  fill(4, 8, 14, 195);
  noStroke();
  rect(0, 0, width, height);

  float pw = 520, ph = 390;
  float px = (width - pw) / 2.0, py = (height - ph) / 2.0;

  fill(14, 22, 34, 245);
  stroke(ac);
  strokeWeight(2.5);
  rect(px, py, pw, ph, 14);

  textAlign(CENTER);
  fill(ac);
  textSize(32);
  text("戰術凍結 // 行動暫停", width / 2.0, py + 62);

  String[] items = {
    "重返戰線 (RESUME)",
    "戰術終端 (SETTINGS)",
    "重啟行動 (RESTART)",
    "返回總部 (MAIN MENU)"
  };

  if (menuCooldown == 0) {
    if (joyDY < -menuThreshold) { pauseCursor = (pauseCursor + 3) % 4; menuCooldown = 14; soundEventTrigger = 5; }
    else if (joyDY > menuThreshold) { pauseCursor = (pauseCursor + 1) % 4; menuCooldown = 14; soundEventTrigger = 5; }
  }

  for (int i = 0; i < items.length; i++) {
    float iy = py + 132 + i * 60;
    if (mouseX > px + 50 && mouseX < px + pw - 50 && mouseY > iy - 34 && mouseY < iy + 14) pauseCursor = i;
    boolean sel = (pauseCursor == i);
    fill(sel ? color(26, 44, 62) : color(18, 26, 36));
    stroke(sel ? ac : color(75, 90, 105));
    rect(px + 50, iy - 34, pw - 100, 46, 8);
    fill(sel ? ac : color(205, 215, 225));
    textSize(21);
    text(items[i], width / 2.0, iy - 2);
  }

  if (joyBtnTriggered) {
    joyBtnTriggered = false;
    executePauseSelection();
  }
}

void executePauseSelection() {
  soundEventTrigger = 5;
  if (pauseCursor == 0) gameScreen = 1;
  else if (pauseCursor == 1) gameScreen = 2;
  else if (pauseCursor == 2) { resetMatch(slaughterMode); startChapter(0); }
  else if (pauseCursor == 3) gameScreen = 0;
}

void render3DScene() {
  background(chapterFogColors[currentChapter]);
  hint(ENABLE_DEPTH_TEST);
  perspective(PI / 3.0, float(width) / float(height), 5.0, 4500.0);

  float sx = (screenShake > 0) ? random(-screenShake, screenShake) : 0;
  float sy = (screenShake > 0) ? random(-screenShake, screenShake) : 0;
  if (screenShake > 0) screenShake *= 0.8;

  float lookX = playerX + sin(playerYaw) * 200;
  float lookZ = playerZ + cos(playerYaw) * 200;
  camera(playerX + sx, -58 + sy, playerZ, lookX, -58, lookZ, 0, 1, 0);

  if (currentChapter == 0) ambientLight(24, 28, 36);
  else if (currentChapter == 1) ambientLight(18, 34, 26);
  else if (currentChapter == 2) ambientLight(38, 16, 18);
  else ambientLight(36, 14, 42);

  color lc = themeColors[customThemeIdx];
  spotLight(red(lc), green(lc), blue(lc),
            playerX, -58, playerZ,
            sin(playerYaw), 0.04, cos(playerYaw),
            customLightAngle, 6);

  float pulse = (sin(frameCount * 0.12) > 0.25) ? 165 : 35;
  color ac = chapterAccentColors[currentChapter];
  pointLight(red(ac) * (pulse / 165.0), green(ac) * (pulse / 165.0), blue(ac) * (pulse / 165.0), 0, -240, 0);

  if (muzzleFlashTimer > 0) {
    pointLight(255, 220, 120, playerX + sin(playerYaw) * 60, -48, playerZ + cos(playerYaw) * 60);
  }

  noStroke();
  fill(chapterFloorColors[currentChapter]);
  beginShape();
  vertex(-1800, 0, -1800);
  vertex(1800, 0, -1800);
  vertex(1800, 0, 1800);
  vertex(-1800, 0, 1800);
  endShape(CLOSE);

  stroke(red(ac) * 0.45, green(ac) * 0.45, blue(ac) * 0.45, 130);
  strokeWeight(1.5);
  for (int g = -1800; g <= 1800; g += 150) {
    line(g, -0.5, -1800, g, -0.5, 1800);
    line(-1800, -0.5, g, 1800, -0.5, g);
  }

  noStroke();
  fill(ac, 90);
  pushMatrix(); translate(0, -1, 0); box(1800, 1, 18); popMatrix();
  pushMatrix(); translate(0, -1, 0); box(18, 1, 1800); popMatrix();

  fill(14, 16, 22);
  beginShape();
  vertex(-1800, -320, -1800);
  vertex(1800, -320, -1800);
  vertex(1800, -320, 1800);
  vertex(-1800, -320, 1800);
  endShape(CLOSE);

  fill(46, 52, 60);
  for (int pipe = -1200; pipe <= 1200; pipe += 600) {
    pushMatrix();
    translate(pipe, -295, 0);
    box(28, 22, 3600);
    popMatrix();
  }

  fill(28, 32, 40);
  pushMatrix(); translate(0, -160, -1800); box(3600, 320, 40); popMatrix();
  pushMatrix(); translate(0, -160, 1800);  box(3600, 320, 40); popMatrix();
  pushMatrix(); translate(-1800, -160, 0); box(40, 320, 3600); popMatrix();
  pushMatrix(); translate(1800, -160, 0);  box(40, 320, 3600); popMatrix();

  for (int i = 0; i < pillars.size(); i++) {
    PVector p = pillars.get(i);
    pushMatrix();
    translate(p.x, -160, p.z);
    if (currentChapter == 1) {
      fill(32, 44, 38);
      box(95, 45, 95);
      pushMatrix(); translate(0, 130, 0); box(95, 45, 95); popMatrix();
      emissive(color(30, 190, 95));
      fill(70, 255, 145, 190);
      box(68, 220, 68);
      emissive(0);
    } else {
      fill(42, 46, 54);
      box(85, 320, 85);
      emissive(ac);
      fill(ac);
      translate(0, -40, 0);
      box(92, 14, 92);
      emissive(0);
    }
    popMatrix();
  }

  noStroke();
  for (int i = 0; i < ambientDust.size(); i++) {
    PVector d = ambientDust.get(i);
    d.y += sin(frameCount * 0.03 + i) * 0.25;
    pushMatrix();
    translate(d.x, d.y, d.z);
    emissive(ac);
    fill(ac, 140);
    sphere(2.5);
    emissive(0);
    popMatrix();
  }

  if (bossActive && activeBoss != null) activeBoss.display();
  for (int i = 0; i < monsters.size(); i++) monsters.get(i).display();
  for (int i = 0; i < bullets.size(); i++) bullets.get(i).display();
  for (int i = 0; i < particles.size(); i++) particles.get(i).display();

  drawFirstPersonGun3D();
}

void drawFirstPersonGun3D() {
  gunKickZ = lerp(gunKickZ, 0, 0.25);

  pushMatrix();
  translate(playerX, -58, playerZ);
  rotateY(playerYaw);
  translate(14, 16, 36 - gunKickZ);

  noStroke();
  if (currentWeapon == 0) {
    fill(44, 52, 64);
    box(9, 10, 44);
    fill(70, 80, 95);
    pushMatrix(); translate(0, -5, -4); box(6, 5, 22); popMatrix();
    emissive(color(0, 180, 220));
    fill(0, 225, 255);
    translate(0, -6, 8);
    box(3.5, 2, 18);
    emissive(0);
  } else if (currentWeapon == 1) {
    fill(95, 62, 40);
    box(11, 11, 36);
    fill(140, 150, 165);
    translate(0, -2, 16);
    box(10, 8, 22);
    fill(255, 110, 40);
    translate(0, 4, -8);
    box(12, 3, 10);
  } else {
    fill(40, 48, 58);
    box(15, 14, 48);
    emissive(color(200, 95, 20));
    fill(255, 140, 35);
    translate(0, 0, 12);
    box(17, 6, 28);
    emissive(0);
  }

  if (muzzleFlashTimer > 0) {
    emissive(color(255, 210, 80));
    fill(255, 240, 150);
    translate(0, 0, 26);
    sphere(random(8, 14));
    emissive(0);
  }
  popMatrix();
}

void updatePlayerAndWeapons() {
  float moveSpeed = 7.5;
  float moveF = 0, moveR = 0;

  if (keyPressed) {
    if (key == 'w' || key == 'W') moveF += 1;
    if (key == 's' || key == 'S') moveF -= 1;
    if (key == 'a' || key == 'A') moveR += 1;
    if (key == 'd' || key == 'D') moveR -= 1;
    if (keyCode == LEFT)  playerYaw += 0.045;
    if (keyCode == RIGHT) playerYaw -= 0.045;
  }

  if (abs(joyDX) > joyDeadzone) playerYaw -= (joyDX / 512.0) * 0.048;
  if (abs(joyDY) > joyDeadzone) moveF -= (joyDY / 512.0);

  if (mouseX > 0 && mouseX < width && (mousePressed || abs(mouseX - pmouseX) > 0)) {
    playerYaw -= (mouseX - pmouseX) * 0.005;
  }

  float nextX = playerX + sin(playerYaw) * moveF * moveSpeed + cos(playerYaw) * moveR * moveSpeed;
  float nextZ = playerZ + cos(playerYaw) * moveF * moveSpeed - sin(playerYaw) * moveR * moveSpeed;
  playerX = constrain(nextX, -1720, 1720);
  playerZ = constrain(nextZ, -1720, 1720);

  qteCursor += qteDir * qteSpeed;
  if (qteCursor >= 1.0) { qteCursor = 1.0; qteDir = -1; }
  if (qteCursor <= 0.0) { qteCursor = 0.0; qteDir = 1; }
  if (critFlash > 0) critFlash--;

  if (fireCooldown > 0) fireCooldown--;
  if (muzzleFlashTimer > 0) muzzleFlashTimer--;
  if (comboTimer > 0) {
    comboTimer--;
    if (comboTimer == 0) {
      comboCount = 0;
      overdriveWarned = false;
    }
  }

  boolean overdrive = (comboCount >= 15);
  if (overdrive && !overdriveWarned) {
    overdriveWarned = true;
    triggerDialogue("突擊兵", "狂暴過載啟動！讓這群怪物見識一下真正的火力！", color(255, 215, 50), 190);
  }

  int delay = overdrive ? max(2, weaponFireDelay[currentWeapon] / 2) : weaponFireDelay[currentWeapon];
  boolean wantsFire = mousePressed || joyBtnHeld || joyBtnTriggered || (keyPressed && key == ' ');
  if (joyBtnTriggered) joyBtnTriggered = false;

  if (wantsFire && fireCooldown == 0) {
    fireCurrentWeapon(overdrive);
    fireCooldown = delay;
  }
}

void fireCurrentWeapon(boolean overdrive) {
  boolean hitYellowDot = abs(qteCursor - qteYellowPos) < 0.085;
  float dmgMult = hitYellowDot ? 2.2 : 1.0;
  boolean isGold = overdrive || hitYellowDot;

  if (hitYellowDot) {
    critFlash = 14;
    comboCount += 2;
    qteYellowPos = random(0.22, 0.85);
    soundEventTrigger = 5;
    triggerDialogue("突擊兵", "PERFECT！命中黃點，黃金爆擊！", color(255, 220, 50), 90);
  }

  muzzleFlashTimer = 4;
  gunKickZ = weaponRecoil[currentWeapon];
  screenShake = max(screenShake, weaponRecoil[currentWeapon] * 0.45);

  float bx = playerX + sin(playerYaw) * 40;
  float bz = playerZ + cos(playerYaw) * 40;

  if (currentWeapon == 0) {
    soundEventTrigger = 1;
    bullets.add(new Bullet3D(bx, -52, bz, playerYaw + random(-0.02, 0.02), 55, (overdrive ? 50 : 34) * dmgMult, 0, isGold));
  } else if (currentWeapon == 1) {
    soundEventTrigger = 2;
    for (int i = -2; i <= 2; i++) {
      bullets.add(new Bullet3D(bx, -52, bz, playerYaw + i * 0.06 + random(-0.015, 0.015), 48, (overdrive ? 36 : 24) * dmgMult, 1, isGold));
    }
  } else {
    soundEventTrigger = 3;
    bullets.add(new Bullet3D(bx, -52, bz, playerYaw + random(-0.05, 0.05), 62, (overdrive ? 34 : 22) * dmgMult, 2, isGold));
  }
}

void updateMonstersAndSpawns() {
  int maxM = bossActive ? 5 : (slaughterMode ? (18 + customSpawnRate * 6) : (6 + waveNumber * 3 * customSpawnRate));
  if (monsters.size() < maxM && random(100) < (bossActive ? 2 : (slaughterMode ? 8 : 3 + customSpawnRate))) {
    spawnMonsterWave(1);
  }

  if (bossActive && activeBoss != null) {
    activeBoss.update();
    if (dist(activeBoss.x, activeBoss.z, playerX, playerZ) < activeBoss.radius + 45) {
      playerHP -= 0.6;
      damageFlash = 14;
      screenShake = max(screenShake, 8);
      if (frameCount % 16 == 0) soundEventTrigger = 6;
      if (playerHP <= 0) { playerHP = 0; gameScreen = 3; }
    }
  }

  if (!slaughterMode && !bossActive && killCount >= waveNumber * 12) {
    waveNumber++;
    playerHP = min(playerMaxHP, playerHP + 25);
    if (waveNumber == 2 && currentChapter < 1) {
      startChapter(1);
      return;
    } else if (waveNumber == 3 && currentChapter < 2) {
      startChapter(2);
      return;
    } else if (waveNumber >= 4 && currentChapter < 3) {
      startChapter(3);
      return;
    }
  }

  for (int i = monsters.size() - 1; i >= 0; i--) {
    Monster3D m = monsters.get(i);
    m.update();
    if (dist(m.x, m.z, playerX, playerZ) < m.radius + 32) {
      playerHP -= m.damage * 0.05;
      damageFlash = 10;
      if (frameCount % 18 == 0) soundEventTrigger = 6;
      if (playerHP <= 30 && !lowHpWarned && playerHP > 0) {
        lowHpWarned = true;
        triggerDialogue("系統警報", "警告！裝甲耐久低於 30%，立刻後退拉開距離！", color(255, 70, 80), 220);
      }
      if (playerHP <= 0) {
        playerHP = 0;
        gameScreen = 3;
      }
    }
  }
}

void spawnMonsterWave(int count) {
  for (int i = 0; i < count; i++) {
    float ang = playerYaw + random(-0.95, 0.95);
    float d = random(720, 1400);
    float mx = constrain(playerX + sin(ang) * d, -1650, 1650);
    float mz = constrain(playerZ + cos(ang) * d, -1650, 1650);
    int type = int(random(4));
    monsters.add(new Monster3D(mx, mz, type));
  }
}

void updateBulletsAndParticles() {
  for (int i = bullets.size() - 1; i >= 0; i--) {
    Bullet3D b = bullets.get(i);
    b.update();
    if (abs(b.x) > 1800 || abs(b.z) > 1800) {
      bullets.remove(i);
      continue;
    }

    if (bossActive && activeBoss != null && dist(b.x, b.z, activeBoss.x, activeBoss.z) < activeBoss.radius + 30) {
      activeBoss.hp -= b.damage;
      activeBoss.hitFlash = 4;
      for (int k = 0; k < 6; k++) particles.add(new Particle3D(b.x, -90, b.z, color(255, 60, 210)));
      bullets.remove(i);
      if (activeBoss.hp <= 0) {
        killCount += 10;
        soundEventTrigger = 4;
        screenShake = 20;
        bossActive = false;
        activeBoss = null;
        gameScreen = 6;
      }
      continue;
    }

    for (int j = monsters.size() - 1; j >= 0; j--) {
      Monster3D m = monsters.get(j);
      if (dist(b.x, b.z, m.x, m.z) < m.radius + 22) {
        m.hp -= b.damage;
        m.hitFlash = 4;
        for (int k = 0; k < 5; k++) particles.add(new Particle3D(b.x, -55, b.z, m.eyeColor));
        if (m.hp <= 0) {
          killCount++;
          comboCount++;
          comboTimer = 150;
          soundEventTrigger = 4;
          screenShake = max(screenShake, m.type == 1 ? 10 : 4);
          for (int k = 0; k < 14; k++) particles.add(new Particle3D(m.x, -60, m.z, m.eyeColor));
          monsters.remove(j);
        }
        bullets.remove(i);
        break;
      }
    }
  }

  for (int i = particles.size() - 1; i >= 0; i--) {
    particles.get(i).update();
    if (particles.get(i).life <= 0) particles.remove(i);
  }
}

void drawYellowDotQTEBar() {
  float barW = 360;
  float barH = 14;
  float bx = (width - barW) / 2.0;
  float by = height / 2.0 + 78;

  fill(12, 18, 26, 210);
  stroke(100, 120, 140);
  strokeWeight(1.5);
  rect(bx, by, barW, barH, 7);

  float yx = bx + qteYellowPos * barW;
  noStroke();
  fill(255, 215, 40, 85);
  ellipse(yx, by + barH / 2.0, 40, 40);
  fill(255, 210, 30);
  ellipse(yx, by + barH / 2.0, 22, 22);

  float cx = bx + qteCursor * barW;
  fill(255);
  stroke(0, 225, 255);
  strokeWeight(2);
  ellipse(cx, by + barH / 2.0, 16, 16);

  textAlign(CENTER);
  fill(255, 220, 80);
  textSize(13);
  text("黃點重疊開火 = 2.2x 爆擊", width / 2.0, by + 32);
}

void drawCombatHUD() {
  color tc = themeColors[customThemeIdx];
  color ac = chapterAccentColors[currentChapter];

  if (bossActive && activeBoss != null) {
    float bw = width * 0.46;
    float bx = (width - bw) / 2.0;
    fill(18, 8, 22, 225);
    stroke(255, 50, 210);
    strokeWeight(2.5);
    rect(bx, 24, bw, 46, 8);
    noStroke();
    fill(255, 45, 190);
    rect(bx + 6, 48, map(max(0, activeBoss.hp), 0, activeBoss.maxHp, 0, bw - 12), 16, 4);
    textAlign(CENTER);
    fill(255, 180, 240);
    textSize(16);
    text("BOSS // NEMESIS 異形母體  [" + int(max(0, activeBoss.hp)) + " / " + int(activeBoss.maxHp) + "]", width / 2.0, 43);
  }

  fill(12, 16, 22, 200);
  stroke(ac);
  strokeWeight(2);
  rect(24, 24, 370, 104, 10);

  fill(ac);
  textAlign(LEFT);
  textSize(17);
  text(slaughterMode ? "殲滅演習：無盡狂潮" : chapterTitles[currentChapter], 42, 52);

  fill(40, 20, 25);
  noStroke();
  rect(42, 66, 320, 16, 4);
  fill(playerHP > 30 ? color(60, 230, 120) : color(245, 55, 65));
  rect(42, 66, map(playerHP, 0, playerMaxHP, 0, 320), 16, 4);

  fill(225);
  textSize(15);
  text("HP: " + int(playerHP) + "   |   KILLS: " + killCount + "   |   WAVE " + waveNumber, 42, 110);

  fill(12, 16, 22, 200);
  stroke(comboCount >= 15 ? color(255, 200, 40) : color(90, 110, 130));
  rect(width - 364, 24, 340, 104, 10);

  textAlign(RIGHT);
  fill(comboCount >= 15 ? color(255, 210, 50) : color(225));
  textSize(24);
  text(comboCount + " COMBO" + (comboCount >= 15 ? " [OVERDRIVE]" : ""), width - 42, 60);

  fill(160, 180, 200);
  textSize(14);
  text("[Q / 滾輪] 換槍  |  [P / ESC] 暫停  |  [B] 跳BOSS", width - 42, 92);
  text("[W/A/S/D] 移動   [滑鼠/方向鍵] 瞄準", width - 42, 114);

  float cx = width / 2.0, cy = height / 2.0;
  noFill();
  stroke(tc);
  strokeWeight(2);
  ellipse(cx, cy, 24, 24);
  line(cx - 18, cy, cx - 8, cy);
  line(cx + 8, cy, cx + 18, cy);
  line(cx, cy - 18, cx, cy - 8);
  line(cx, cy + 8, cx, cy + 18);

  fill(12, 16, 22, 215);
  stroke(tc);
  rect((width - 460) / 2.0, height - 66, 460, 44, 10);
  textAlign(CENTER);
  fill(tc);
  textSize(18);
  text("WEAPON: " + weaponNames[currentWeapon], width / 2.0, height - 38);
}

void drawRadioDialogueBox() {
  if (dialogueTimer <= 0) return;
  dialogueTimer--;
  if (dialogueCharCount < activeDialogue.length()) dialogueCharCount += 2;
  String shown = activeDialogue.substring(0, min(dialogueCharCount, activeDialogue.length()));

  float bw = 740, bh = 78;
  float bx = (width - bw) / 2.0, by = height - 156;

  fill(10, 16, 24, 232);
  stroke(speakerColor);
  strokeWeight(2);
  rect(bx, by, bw, bh, 10);

  fill(speakerColor);
  textAlign(LEFT);
  textSize(16);
  text("[ " + activeSpeaker + " ]", bx + 24, by + 28);

  fill(240, 245, 250);
  textSize(20);
  text(shown, bx + 24, by + 58);
}

void drawGameOverScreen() {
  drawAnimatedMenuBackground(color(255, 65, 75));
  textAlign(CENTER);
  fill(245, 55, 65);
  textSize(54);
  text("SIGNAL LOST // 戰士陣亡", width / 2.0, height * 0.36);

  fill(235);
  textSize(26);
  text("最終殲滅異形數：" + killCount + " 隻（抵達第 " + (currentChapter + 1) + " 幕）", width / 2.0, height * 0.48);

  fill(themeColors[customThemeIdx]);
  textSize(22);
  text("按下【空白鍵 / 搖桿按鈕 / 滑鼠點擊】返回總部", width / 2.0, height * 0.62);

  if (joyBtnTriggered) {
    joyBtnTriggered = false;
    gameScreen = 0;
  }
}

void drawVictoryScreen() {
  drawAnimatedMenuBackground(color(255, 215, 60));
  textAlign(CENTER);
  fill(255, 215, 60);
  textSize(54);
  text("MISSION ACCOMPLISHED // 行動成功", width / 2.0, height * 0.34);

  fill(255, 110, 220);
  textSize(28);
  text("成功殲滅最終 BOSS：NEMESIS 異形母體！", width / 2.0, height * 0.45);

  fill(235);
  textSize(24);
  text("最終總擊殺數：" + killCount + " 隻", width / 2.0, height * 0.54);

  fill(90, 225, 255);
  textSize(22);
  text("按下【空白鍵 / 搖桿按鈕 / 滑鼠點擊】返回總部", width / 2.0, height * 0.66);

  if (joyBtnTriggered) {
    joyBtnTriggered = false;
    gameScreen = 0;
  }
}

void keyPressed() {
  if (key == ESC) {
    key = 0;
    if (gameScreen == 1) { pauseCursor = 0; gameScreen = 4; soundEventTrigger = 5; }
    else if (gameScreen == 4) { gameScreen = 1; soundEventTrigger = 5; }
    else if (gameScreen == 2) { gameScreen = 0; }
    return;
  }
  if (gameScreen == 0) {
    if (keyCode == UP || key == 'w' || key == 'W') { menuCursor = (menuCursor + 3) % 4; soundEventTrigger = 5; }
    if (keyCode == DOWN || key == 's' || key == 'S') { menuCursor = (menuCursor + 1) % 4; soundEventTrigger = 5; }
    if (key == ' ' || keyCode == ENTER) executeMenuSelection();
  } else if (gameScreen == 2) {
    if (keyCode == UP || key == 'w' || key == 'W') { customCursor = (customCursor + 4) % 5; soundEventTrigger = 5; }
    if (keyCode == DOWN || key == 's' || key == 'S') { customCursor = (customCursor + 1) % 5; soundEventTrigger = 5; }
    if (keyCode == LEFT || key == 'a' || key == 'A') adjustCustomOption(-1);
    if (keyCode == RIGHT || key == 'd' || key == 'D') adjustCustomOption(1);
    if (key == ' ' || keyCode == ENTER) {
      if (customCursor == 4) gameScreen = 0;
      else adjustCustomOption(1);
    }
  } else if (gameScreen == 4) {
    if (keyCode == UP || key == 'w' || key == 'W') { pauseCursor = (pauseCursor + 3) % 4; soundEventTrigger = 5; }
    if (keyCode == DOWN || key == 's' || key == 'S') { pauseCursor = (pauseCursor + 1) % 4; soundEventTrigger = 5; }
    if (key == ' ' || keyCode == ENTER) executePauseSelection();
    if (key == 'p' || key == 'P') gameScreen = 1;
  } else if (gameScreen == 1) {
    if (key == 'q' || key == 'Q') switchWeapon();
    if (key == 'p' || key == 'P') { pauseCursor = 0; gameScreen = 4; soundEventTrigger = 5; }
    if (key == 'b' || key == 'B') { startChapter(3); }
  } else if (gameScreen == 3 || gameScreen == 6) {
    if (key == ' ' || keyCode == ENTER) gameScreen = 0;
  }
}

void mousePressed() {
  if (gameScreen == 0) executeMenuSelection();
  else if (gameScreen == 4) executePauseSelection();
  else if (gameScreen == 2) {
    if (customCursor == 4) gameScreen = 0;
    else adjustCustomOption(1);
  } else if (gameScreen == 3 || gameScreen == 6) gameScreen = 0;
}

void mouseWheel(MouseEvent event) {
  if (gameScreen == 1) switchWeapon();
}

void switchWeapon() {
  currentWeapon = (currentWeapon + 1) % 3;
  soundEventTrigger = 5;
  if (currentWeapon == 0) triggerDialogue("突擊兵", "已切換：戰術脈衝步槍。", color(80, 235, 255), 130);
  else if (currentWeapon == 1) triggerDialogue("突擊兵", "地獄火霰彈槍上膛！", color(255, 140, 60), 130);
  else triggerDialogue("突擊兵", "電漿重機槍預熱完成，火力全開！", color(190, 100, 255), 130);
}

class Bullet3D {
  float x, y, z, yaw, speed, damage;
  int type;
  boolean overdrive;
  Bullet3D(float x, float y, float z, float yaw, float speed, float damage, int type, boolean overdrive) {
    this.x = x; this.y = y; this.z = z; this.yaw = yaw;
    this.speed = speed; this.damage = damage; this.type = type; this.overdrive = overdrive;
  }
  void update() {
    x += sin(yaw) * speed;
    z += cos(yaw) * speed;
  }
  void display() {
    pushMatrix();
    translate(x, y, z);
    rotateY(yaw);
    noStroke();
    color c = overdrive ? color(255, 215, 50) : (type == 0 ? color(80, 235, 255) : (type == 1 ? color(255, 130, 50) : color(190, 90, 255)));
    emissive(c);
    fill(c);
    box(3, 3, 22);
    emissive(0);
    popMatrix();
  }
}

class Monster3D {
  float x, z, speed, hp, radius, damage;
  int type, hitFlash;
  color bodyColor, eyeColor;
  Monster3D(float x, float z, int type) {
    this.x = x; this.z = z; this.type = type;
    if (type == 0) {
      speed = random(3.2, 4.4); hp = 60; radius = 26; damage = 14;
      bodyColor = color(48, 56, 52); eyeColor = color(85, 255, 100);
    } else if (type == 1) {
      speed = random(2.0, 2.7); hp = 180; radius = 42; damage = 26;
      bodyColor = color(58, 35, 52); eyeColor = color(255, 65, 85);
    } else if (type == 2) {
      speed = random(3.4, 4.6); hp = 85; radius = 28; damage = 18;
      bodyColor = color(36, 26, 60); eyeColor = color(190, 90, 255);
    } else {
      speed = random(3.8, 5.0); hp = 50; radius = 28; damage = 16;
      bodyColor = color(56, 40, 34); eyeColor = color(255, 145, 35);
    }
  }
  void update() {
    float ang = atan2(playerX - x, playerZ - z);
    x += sin(ang) * speed;
    z += cos(ang) * speed;
    if (hitFlash > 0) hitFlash--;
  }
  void display() {
    float ang = atan2(playerX - x, playerZ - z);
    float bob = abs(sin(frameCount * 0.2 + x * 0.05)) * 10;
    float armSwing = sin(frameCount * 0.22 + x * 0.05) * 12;
    pushMatrix();
    translate(x, (type == 2 ? -95 - sin(frameCount * 0.1 + x) * 18 : -radius - 15 - bob), z);
    rotateY(ang);
    noStroke();

    fill(hitFlash > 0 ? color(255) : bodyColor);

    if (type == 0) {
      box(radius * 1.4, radius * 2.1, radius * 1.2);
      pushMatrix(); translate(-radius * 0.9, -4, armSwing); box(radius * 0.4, radius * 1.2, radius * 0.4); popMatrix();
      pushMatrix(); translate(radius * 0.9, -4, -armSwing); box(radius * 0.4, radius * 1.2, radius * 0.4); popMatrix();
      emissive(eyeColor); fill(eyeColor);
      translate(-10, -14, radius * 0.65); sphere(5);
      translate(20, 0, 0); sphere(5);
      emissive(0);
    } else if (type == 1) {
      box(radius * 1.6, radius * 2.2, radius * 1.4);
      pushMatrix(); translate(-radius * 1.0, -radius * 0.6, 0); box(24, 34, 48); popMatrix();
      pushMatrix(); translate(radius * 1.0, -radius * 0.6, 0); box(24, 34, 48); popMatrix();
      emissive(eyeColor); fill(eyeColor);
      translate(-14, -18, radius * 0.72); sphere(6);
      translate(28, 0, 0); sphere(6);
      emissive(0);
    } else if (type == 2) {
      sphere(radius * 0.95);
      emissive(eyeColor); fill(eyeColor);
      pushMatrix(); rotateX(frameCount * 0.08); box(radius * 2.2, 5, 5); popMatrix();
      pushMatrix(); rotateZ(-frameCount * 0.08); box(5, radius * 2.2, 5); popMatrix();
      sphere(radius * 0.42);
      emissive(0);
    } else {
      box(radius * 1.5, 22, radius * 1.6);
      stroke(bodyColor); strokeWeight(5);
      for (int leg = -1; leg <= 1; leg++) {
        float swing = sin(frameCount * 0.35 + leg * 2) * 8;
        line(-16, 0, leg * 18, -48, 20, leg * 24 + swing);
        line(16, 0, leg * 18, 48, 20, leg * 24 - swing);
      }
      noStroke();
      emissive(eyeColor); fill(eyeColor);
      translate(-9, -4, radius * 0.85); sphere(4.5);
      translate(18, 0, 0); sphere(4.5);
      emissive(0);
    }
    popMatrix();
  }
}

class Boss3D {
  float x, z, hp, maxHp, radius, speed;
  int hitFlash;
  Boss3D(float x, float z) {
    this.x = x; this.z = z;
    this.maxHp = this.hp = 1800;
    this.radius = 95;
    this.speed = 2.0;
    this.hitFlash = 0;
  }
  void update() {
    float ang = atan2(playerX - x, playerZ - z);
    x += sin(ang) * speed;
    z += cos(ang) * speed;
    if (hitFlash > 0) hitFlash--;
  }
  void display() {
    float ang = atan2(playerX - x, playerZ - z);
    float hover = sin(frameCount * 0.06) * 14;
    pushMatrix();
    translate(x, -135 + hover, z);
    rotateY(ang);
    noStroke();

    fill(hitFlash > 0 ? color(255) : color(38, 16, 46));
    box(130, 190, 110);

    emissive(color(255, 45, 190));
    fill(255, 60, 210);
    pushMatrix();
    rotateY(frameCount * 0.05);
    rotateX(0.4);
    box(230, 12, 12);
    rotateZ(HALF_PI);
    box(230, 12, 12);
    popMatrix();

    sphere(36 + sin(frameCount * 0.2) * 5);

    emissive(color(255, 40, 60));
    fill(255, 60, 80);
    translate(-34, -58, 58); sphere(9);
    translate(22, 0, 0); sphere(7);
    translate(24, 0, 0); sphere(7);
    translate(22, 0, 0); sphere(9);
    emissive(0);
    popMatrix();
  }
}

class Particle3D {
  float x, y, z, vx, vy, vz, life;
  color c;
  Particle3D(float x, float y, float z, color c) {
    this.x = x; this.y = y; this.z = z; this.c = c;
    vx = random(-8, 8); vy = random(-8, 4); vz = random(-8, 8);
    life = 255;
  }
  void update() {
    x += vx; y += vy; z += vz;
    vy += 0.4; life -= 16;
  }
  void display() {
    pushMatrix();
    translate(x, y, z);
    noStroke();
    emissive(c);
    fill(c, life);
    sphere(4);
    emissive(0);
    popMatrix();
  }
}

void startCombatAudioEngine() {
  Thread audioThread = new Thread(new Runnable() {
    public void run() {
      try {
        float sampleRate = 44100;
        AudioFormat af = new AudioFormat(sampleRate, 16, 2, true, false);
        DataLine.Info info = new DataLine.Info(SourceDataLine.class, af);
        SourceDataLine sdl = (SourceDataLine) AudioSystem.getLine(info);
        sdl.open(af, 4096);
        sdl.start();

        long stepCounter = 0;
        double[] bassNotes = {55.0, 55.0, 65.41, 73.42, 55.0, 55.0, 82.41, 73.42};

        while (audioRunning) {
          int chunkMs = 80;
          int numSamples = (int)((chunkMs / 1000.0) * sampleRate);
          byte[] buf = new byte[numSamples * 4];
          int trig = soundEventTrigger;
          if (soundEventTrigger > 0) soundEventTrigger = 0;

          double bassFreq = bassNotes[(int)((stepCounter / 3) % bassNotes.length)];
          stepCounter++;

          for (int i = 0; i < numSamples; i++) {
            double t = i / sampleRate;
            double p = (double)i / numSamples;
            double sig = 0;

            if (bgmEnabled && hwSoundOn && gameScreen != 4) {
              double bassEnv = Math.exp(-p * 3.5);
              sig += Math.sin(2 * Math.PI * bassFreq * t) * 0.14 * bassEnv;
              if (stepCounter % 4 == 0) {
                sig += Math.sin(2 * Math.PI * 110 * Math.exp(-p * 12) * t) * 0.22 * (1.0 - p);
              }
            }

            if (sfxEnabled && hwSoundOn) {
              if (trig == 1) {
                double env = Math.pow(1.0 - p, 2.2);
                sig += ((Math.random() * 2 - 1) * 0.55 + Math.sin(2 * Math.PI * 420 * (1 - p * 0.6) * t) * 0.45) * env;
              } else if (trig == 2) {
                double env = Math.pow(1.0 - p, 1.5);
                sig += ((Math.random() * 2 - 1) * 0.75 + Math.sin(2 * Math.PI * 125 * (1 - p * 0.5) * t) * 0.65) * env;
              } else if (trig == 3) {
                double env = Math.pow(1.0 - p, 2.0);
                sig += (Math.sin(2 * Math.PI * 760 * (1 - p * 0.7) * t) * 0.5 + (Math.random() * 2 - 1) * 0.3) * env;
              } else if (trig == 4) {
                sig += (Math.random() * 2 - 1) * 0.45 * (1.0 - p);
              } else if (trig == 5) {
                sig += Math.sin(2 * Math.PI * 980 * t) * 0.35 * Math.pow(1.0 - p, 3.0);
              } else if (trig == 6) {
                sig += Math.sin(2 * Math.PI * 160 * t) * 0.45 * (1.0 - p);
              }
            }

            short val = (short)constrain((float)(sig * 24000.0), -32000, 32000);
            int idx = i * 4;
            buf[idx] = (byte)(val & 0xFF);
            buf[idx + 1] = (byte)((val >> 8) & 0xFF);
            buf[idx + 2] = (byte)(val & 0xFF);
            buf[idx + 3] = (byte)((val >> 8) & 0xFF);
          }
          sdl.write(buf, 0, buf.length);
        }
        sdl.drain();
        sdl.close();
      } catch (Exception e) {
        println("Audio skipped: " + e.getMessage());
      }
    }
  });
  audioThread.setDaemon(true);
  audioThread.start();
}

void exit() {
  audioRunning = false;
  super.exit();
}

void serialEvent(Serial myPort) {
  String inString = myPort.readStringUntil('\n');
  if (inString != null) {
    inString = trim(inString);
    int[] data = int(split(inString, ','));
    if (data.length == 8) {
      int rawX = data[0];
      int rawY = data[1];
      joyDX = (abs(rawX) < joyDeadzone) ? 0 : rawX;
      joyDY = (abs(rawY) < joyDeadzone) ? 0 : rawY;

      if (data[2] == 1) {
        joyBtnTriggered = true;
        joyBtnHeld = true;
      } else {
        joyBtnHeld = false;
      }
      hwSysState = data[3];
      hwParam1 = data[4];
      hwParam2 = data[5];
      hwSoundOn = (data[6] == 1);
      hwAdminCursor = data[7];
    }
  }
}
