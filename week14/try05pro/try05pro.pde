import processing.serial.*;
import javax.sound.sampled.*;

String myComPort = "COM3"; 

Serial myPort;
int currentPos = 0;
int score = 0;
int highScore = 0;
int gameState = 0; // 0=進行中, 1=命中, 2=失敗, 3=管理者模式, 4=護盾抵銷失誤, 5=10層破關大結局
int targetPos1 = 4;
int targetPos2 = -1;
int targetPos3 = -1;
int speedLevel = 3;
int adminCursor = 0;
int targetCount = 1;
boolean soundEnabled = true;
int virusPos = -1;
boolean hasShield = false;
String statusMsg = "";

// 寫實恐怖氛圍變數
float scanlineY = 0;
float flickerAlpha = 255; // 故障日光燈閃爍亮度
PFont horrorFont;
String currentDialogue = "別發出聲音……電路板還有一點微弱電力，快解開安全鎖……";
int lastTrackedState = -1;
int lastTrackedScore = 0;
int shieldBreakFlash = 0;

// 劇情與驚嚇變數
boolean showIntroComic = true;
int comicPage = 0;
int scareTimer = 0;
int lastScareScore = -1;

// 背景噪點與血漬預先生成（確保全螢幕流暢 60FPS）
PGraphics grungeLayer;

// 原生 Java 16-bit 立體聲恐怖音效引擎
volatile boolean audioRunning = true;
int bgmStep = 0;
// 陰森減二度與三全音恐怖音階 (C2, Db2, Gb2, C2, B1, F2, E2, Bb1)
double[] horrorFreqs = {65.41, 69.30, 92.50, 65.41, 61.74, 87.31, 82.41, 58.27};

String[] winQuotes = {
  "喀嚓……生鏽的門栓鬆開了一層……別停下來！",
  "成功了！電路火花暫時逼退了門外的東西！",
  "手別抖……這道神經鎖已經被你強行燒斷了！",
  "很好！推進器壓力正在上升，我們還有機會活著離開！",
  "繼續！我聽見它在通風管裡爬行的聲音越來越近了！"
};

String[] tauntQuotes = {
  "完了……密碼按錯的警報聲把『它』引過來了……",
  "你的手在發抖對吧？它就在強化玻璃後面看著你……",
  "系統短路！血從門縫滲進來了，快重新連接！",
  "別閉上眼睛！一旦停下來，我們都會變成艙壁上的肉泥！",
  "按歪了……它在笑，那個沒有臉的東西在發出笑聲……",
  "神經同步崩潰！再這樣下去逃生艙根本無法點火！"
};

String[] idleQuotes = {
  "噓……聽到了嗎？有濕黏的東西正在刮擦艙門……",
  "避開那些蠕動的紅色寄生卵！碰到會直接感染系統！",
  "撐住……只要連續三次精準接通，就能啟動高壓電網護盾！"
};

String[] hallucinationWords = {
  "就在你背後", "逃不掉的", "不要回頭", "門快被抓破了", "救命", "好黑", "它看見你了"
};

void setup() {
  fullScreen(); // 全螢幕啟動
  noSmooth();   // 關閉平滑濾鏡，呈現銳利的像素寫實顆粒感
  
  horrorFont = createFont("Microsoft JhengHei Bold", 26);
  textFont(horrorFont);

  buildGrungeTexture();
  startHorrorAudioThread();
  
  try {
    myPort = new Serial(this, myComPort, 9600);
    myPort.bufferUntil('\n');
    statusMsg = "緊急終端連線成功 // 埠號: " + myComPort;
  } catch (Exception e) {
    statusMsg = "通訊中斷！無法連接 " + myComPort + "（請檢查傳輸線或關閉 Arduino 監控視窗）";
    println(e.getMessage());
  }
}

// 預先繪製生鏽鐵壁、像素噪點與乾涸血漬圖層
void buildGrungeTexture() {
  grungeLayer = createGraphics(width, height);
  grungeLayer.beginDraw();
  grungeLayer.noStroke();
  // 像素金屬顆粒噪點
  int pSize = 4;
  for (int y = 0; y < height; y += pSize) {
    for (int x = 0; x < width; x += pSize) {
      float n = noise(x * 0.015, y * 0.015);
      int shade = int(map(n, 0, 1, 6, 22));
      // 偶爾加入鐵鏽暗褐色
      if (n > 0.72) {
        grungeLayer.fill(shade + 12, shade + 2, shade, 180);
      } else {
        grungeLayer.fill(shade, shade + 2, shade + 3, 180);
      }
      grungeLayer.rect(x, y, pSize, pSize);
    }
  }
  // 繪製像素乾涸血漬與垂流痕跡
  randomSeed(666);
  for (int b = 0; b < 38; b++) {
    float bx = random(width);
    float by = random(height);
    float bw = random(16, 65);
    float bh = random(12, 45);
    grungeLayer.fill(75, 4, 8, random(60, 130));
    grungeLayer.rect(bx, by, bw, bh);
    // 垂流血條
    grungeLayer.rect(bx + bw * 0.3, by, 6, random(40, 160));
  }
  grungeLayer.endDraw();
}

void draw() {
  // 模擬接触不良的日光燈管隨機閃爍
  if (random(1) < 0.06) {
    flickerAlpha = random(90, 170);
  } else {
    flickerAlpha = lerp(flickerAlpha, 255, 0.25);
  }

  if (showIntroComic) {
    drawHorrorComicScreen();
    drawHorrorPostProcessing();
    return;
  }

  updateCharacterAndEvents();

  if (gameState == 5) {
    drawVictoryEndingScreen();
    drawHorrorPostProcessing();
    return;
  }

  if (scareTimer > 0) {
    scareTimer--;
    drawMonsterJumpScare();
    drawHorrorPostProcessing();
    return;
  }

  if (gameState == 3) {
    drawHorrorAdminScreen();
    drawHorrorPostProcessing();
    return;
  }

  int level = (score / 2) + 1;
  if (level > 5) level = 5;

  pushMatrix();
  // 隨時帶有微幅神經緊繃抖動；失敗時劇烈震盪
  if (gameState == 2 || shieldBreakFlash > 0) {
    translate(random(-12, 12), random(-9, 9));
    if (shieldBreakFlash > 0) shieldBreakFlash--;
  } else if (level >= 3) {
    translate(random(-1.5, 1.5), random(-1.5, 1.5));
  }

  // 深沉寫實恐怖底色
  if (shieldBreakFlash > 0) {
    background(55, 42, 8);
  } else if (gameState == 1) {
    background(10, 26, 20);
  } else if (gameState == 2) {
    background(48, 3, 6);
  } else {
    background(8, 9, 11);
  }

  // 疊加生鏽血跡金屬牆面
  tint(255, flickerAlpha);
  image(grungeLayer, 0, 0);
  noTint();

  // 高度越高（怪物越近），血紅警報導光越濃
  if (level >= 2 || gameState == 2) {
    float pulse = (sin(frameCount * 0.1) + 1) * 0.5;
    fill(130, 0, 10, (gameState == 2 ? 95 : level * 11) * pulse);
    noStroke();
    rect(0, 0, width, height);
  }

  // 高難度時背景閃現精神污染幻覺文字
  if (level >= 3 && random(1) < 0.08) {
    fill(180, 15, 25, random(40, 110));
    textAlign(CENTER);
    textSize(random(28, 54));
    text(hallucinationWords[int(random(hallucinationWords.length))], random(150, width - 150), random(120, height - 120));
  }

  drawHorrorHudFrame(level);
  drawHorrorStatusPanels();
  int activeTargets = drawBioNeuralNodes();
  drawSurvivorAndDialogue(activeTargets);
  drawHorrorPostProcessing();

  popMatrix();
}

// =========================================================================
// ★ 寫實恐怖音效引擎（低頻心跳＋電流白噪音＋高頻耳鳴尖嘯） ★
// =========================================================================
void startHorrorAudioThread() {
  Thread bgmThread = new Thread(new Runnable() {
    public void run() {
      try {
        float sampleRate = 44100;
        AudioFormat af = new AudioFormat(sampleRate, 16, 2, true, false);
        DataLine.Info info = new DataLine.Info(SourceDataLine.class, af);
        SourceDataLine sdl = (SourceDataLine) AudioSystem.getLine(info);
        sdl.open(af, 8192);
        sdl.start();

        while (audioRunning) {
          if (!soundEnabled) {
            Thread.sleep(100);
            continue;
          }

          int level = (score / 2) + 1;
          int noteMs = constrain(270 - level * 24, 120, 270);
          if (scareTimer > 0) noteMs = 60;
          if (gameState == 5) noteMs = 200;

          double freq;
          double screechFreq = 0;
          double noiseLevel = 0.08; // 模擬老舊太空艙電流底噪

          if (gameState == 5) {
            double[] winNotes = {220.00, 277.18, 329.63, 440.00};
            freq = winNotes[bgmStep % winNotes.length];
            noiseLevel = 0.02;
          } else if (scareTimer > 0) {
            // 怪物貼臉：極端不協和高頻尖叫＋爆裂雜訊
            freq = 95 + (bgmStep % 2) * 65;
            screechFreq = 1150 + (bgmStep % 4) * 260;
            noiseLevel = 0.45;
          } else if (gameState == 2) {
            // 失敗：低沉窒息聲＋刺耳高頻耳鳴 (2400Hz)
            freq = 48.0;
            screechFreq = 2400.0;
            noiseLevel = 0.25;
          } else {
            // 探索與破解中：陰森低頻心跳＋偶發金屬刮擦泛音
            freq = horrorFreqs[bgmStep % horrorFreqs.length];
            if (bgmStep % 4 == 0) screechFreq = freq * 7.5; // 刺耳不協和音程
            noiseLevel = 0.06 + level * 0.02;
          }

          int numSamples = (int)((noteMs / 1000.0) * sampleRate);
          byte[] buf = new byte[numSamples * 4];

          for (int i = 0; i < numSamples; i++) {
            double t = i / sampleRate;
            double env = Math.max(0.0, 1.0 - (double)i / numSamples);
            // 深沉壓迫脈衝波
            double darkWave = 0.65 * Math.sin(2.0 * Math.PI * freq * t)
                            + 0.35 * (((t * freq * 0.5) % 1.0) * 2.0 - 1.0);
            if (screechFreq > 0) {
              darkWave += 0.30 * Math.sin(2.0 * Math.PI * screechFreq * t);
            }
            // 加入電流白噪音增加寫實恐怖感
            double staticNoise = (Math.random() * 2.0 - 1.0) * noiseLevel;
            double finalSignal = darkWave * env + staticNoise;

            short sampleVal = (short)(constrain((float)(finalSignal * 19500.0), -32000, 32000));
            int idx = i * 4;
            buf[idx]     = (byte)(sampleVal & 0xFF);
            buf[idx + 1] = (byte)((sampleVal >> 8) & 0xFF);
            buf[idx + 2] = (byte)(sampleVal & 0xFF);
            buf[idx + 3] = (byte)((sampleVal >> 8) & 0xFF);
          }

          sdl.write(buf, 0, buf.length);
          bgmStep++;
          Thread.sleep(20);
        }
        sdl.drain();
        sdl.close();
      } catch (Exception e) {
        println("音效啟動異常: " + e.getMessage());
      }
    }
  });
  bgmThread.setDaemon(true);
  bgmThread.start();
}

void exit() {
  audioRunning = false;
  super.exit();
}

void mousePressed() {
  if (showIntroComic) {
    comicPage++;
    if (comicPage > 2) showIntroComic = false;
  }
}

void keyPressed() {
  if (showIntroComic) {
    comicPage++;
    if (comicPage > 2) showIntroComic = false;
  }
}

void updateCharacterAndEvents() {
  if (score > 0 && score < 10 && score % 3 == 0 && score != lastScareScore && gameState != 2) {
    scareTimer = 95;
    lastScareScore = score;
  }
  if (score == 0) {
    lastScareScore = -1;
  }

  if (gameState != lastTrackedState || score != lastTrackedScore) {
    if (gameState == 4) {
      shieldBreakFlash = 28;
      currentDialogue = "滋滋——！！高壓電弧護盾燒毀了，但替你擋下了致命一擊！";
    } else if (gameState == 1) {
      if (hasShield && score % 3 == 0) {
        currentDialogue = "三層電路接通！【高壓電網護盾】已啟動，可抵銷一次失誤！";
      } else {
        currentDialogue = winQuotes[int(random(winQuotes.length))];
      }
    } else if (gameState == 2) {
      currentDialogue = tauntQuotes[int(random(tauntQuotes.length))];
    } else if (gameState == 0 && lastTrackedState == 2) {
      currentDialogue = "備用蓄電池還在冒煙……趁怪物還沒撞破艙門，快重試！";
    } else if (gameState == 0 && lastTrackedState == 1) {
      currentDialogue = idleQuotes[int(random(idleQuotes.length))];
    }
    lastTrackedState = gameState;
    lastTrackedScore = score;
  }
}

// =========================================================================
// ★ 開場劇情：像素寫實恐怖漫畫（生還者日誌） ★
// =========================================================================
void drawHorrorComicScreen() {
  background(6, 7, 9);
  image(grungeLayer, 0, 0);

  float marginX = width * 0.08;
  float panelW = width - marginX * 2;
  float panelH = height * 0.48;
  float panelY = height * 0.14;

  // 頂部血漬檔案標題
  fill(130, 12, 18);
  noStroke();
  rect(marginX, height * 0.04, panelW, 50);
  fill(235, 225, 215);
  textAlign(CENTER);
  textSize(24);
  text("【絕密殘留影像 // USCSS 冥河號生還者日誌 - 0" + (comicPage + 1) + " / 03】", width/2, height * 0.04 + 34);

  // 漫畫主畫框（斑駁鐵框）
  fill(12, 13, 16);
  stroke(comicPage == 1 ? color(190, 15, 25) : color(95, 100, 105));
  strokeWeight(5);
  rect(marginX, panelY, panelW, panelH);

  // 畫框內故障燈光閃爍
  fill(200, 210, 220, flickerAlpha * 0.06);
  noStroke();
  rect(marginX + 5, panelY + 5, panelW - 10, panelH - 10);

  int pScale = max(10, int(height / 52));

  if (comicPage == 0) {
    drawRealisticSpaceship(width * 0.25, panelY + panelH * 0.25, pScale, false);
    drawRealisticHorrorMonster(width * 0.58, panelY + panelH * 0.12, pScale);
    fill(195, 20, 30);
    textAlign(CENTER);
    textSize(32);
    text("「……艙壁被撕開了……全體船員無一生還……」", width/2, panelY + panelH * 0.88);
  } else if (comicPage == 1) {
    pushMatrix();
    translate(random(-6, 6), random(-6, 6));
    drawRealisticSurvivor(width * 0.26, panelY + panelH * 0.16, pScale, true);
    drawRealisticHorrorMonster(width * 0.54, panelY + panelH * 0.08, int(pScale * 1.15));
    fill(220, 30, 35);
    textAlign(CENTER);
    textSize(34);
    text("別回頭！！它就在你背後！！", width/2, panelY + panelH * 0.88);
    popMatrix();
  } else {
    drawRealisticSpaceship(width * 0.24, panelY + panelH * 0.25, pScale, true);
    drawRealisticBloodyLock(width * 0.60, panelY + panelH * 0.18, pScale);
    fill(220, 40, 45);
    textAlign(CENTER);
    textSize(30);
    text("[ 緊急警報：逃生艙點火鎖已遭血液與黏液短路鎖死 ]", width/2, panelY + panelH * 0.88);
  }

  // 下方做舊泛黃文件對話框
  float bubbleY = panelY + panelH + height * 0.04;
  float bubbleH = height * 0.21;

  fill(215, 208, 192);
  stroke(20, 15, 15);
  strokeWeight(5);
  rect(marginX, bubbleY, panelW, bubbleH);
  // 尖角指向角色
  triangle(marginX + panelW * 0.22, bubbleY, marginX + panelW * 0.25, bubbleY - 26, marginX + panelW * 0.28, bubbleY);

  fill(22, 18, 18);
  textAlign(LEFT);
  textSize(23);
  if (comicPage == 0) {
    text("通訊員 V-07（喘息聲）：「貨艙裡的標本逃出來了……那東西沒有眼睛，卻能聽見心跳……」", marginX + 35, bubbleY + bubbleH * 0.38);
    text("日誌紀錄：整艘太空船陷入死寂，你拖著受傷的身體衝向最後一艘逃生艙。", marginX + 35, bubbleY + bubbleH * 0.74);
  } else if (comicPage == 1) {
    text("通訊員 V-07：「門要關上了！快！它伸出滿是黏液的利爪卡住了氣密門！！」", marginX + 35, bubbleY + bubbleH * 0.38);
    text("日誌紀錄：隔著布滿血手印的觀察窗，那顆慘白的頭骨正死死貼在玻璃上。", marginX + 35, bubbleY + bubbleH * 0.74);
  } else {
    text("逃生艙廣播：「主推進器需要手動接通 10 層生物神經鎖才能點火脫離！」", marginX + 35, bubbleY + bubbleH * 0.38);
    text("通訊員 V-07：「抓準電火花閃爍的瞬間按下搖桿！避開紅色寄生卵，別被它嚇到！」", marginX + 35, bubbleY + bubbleH * 0.74);
  }

  fill(200, 45, 50);
  textAlign(RIGHT);
  textSize(19);
  if (comicPage < 2) {
    text(">> 點擊滑鼠左鍵 或 按任意鍵翻閱下一頁日誌 ( " + (comicPage + 1) + " / 3 ) >>", width - marginX, height - 22);
  } else {
    text(">> 點擊滑鼠左鍵 或 按任意鍵，立即啟動逃生艙破解程序！ >>", width - marginX, height - 22);
  }
}

// =========================================================================
// ★ 極限突發驚嚇：巨型寫實像素異形貼臉嘶吼 (Jump Scare) ★
// =========================================================================
void drawMonsterJumpScare() {
  // 高頻血紅與死白閃頻
  if (frameCount % 3 == 0) {
    background(165, 0, 12);
  } else if (frameCount % 3 == 1) {
    background(5, 5, 5);
  } else {
    background(45, 0, 5);
  }

  pushMatrix();
  translate(random(-32, 32), random(-26, 26));

  int giantPixel = max(28, int(height / 18));
  float monsterX = width / 2.0 - (16 * giantPixel) / 2.0;
  float monsterY = height * 0.04;
  drawRealisticHorrorMonster(monsterX, monsterY, giantPixel);

  fill(235, 225, 210);
  textAlign(CENTER);
  textSize(54);
  text("！！它撞破氣密窗了！！", width/2, height * 0.84);
  
  fill(255, 45, 55);
  textSize(28);
  text("別鬆開搖桿！！穩住呼吸！！", width/2, height * 0.91);
  popMatrix();
}

// =========================================================================
// ★ 10 層破關大結局畫面 ★
// =========================================================================
void drawVictoryEndingScreen() {
  background(8, 12, 18);
  image(grungeLayer, 0, 0);

  int pScale = max(11, int(height / 48));
  float shipY = height * 0.34 + sin(frameCount * 0.2) * 10;
  drawRealisticSpaceship(width/2 - 8 * pScale, shipY, pScale, false);

  // 引擎點火尾焰
  noStroke();
  fill(255, 140, 20);
  rect(width/2 - 24, shipY + 10 * pScale, 48, random(40, 85));
  fill(255, 240, 180);
  rect(width/2 - 12, shipY + 10 * pScale, 24, random(20, 50));

  fill(175, 140, 45);
  rect(width * 0.12, height * 0.07, width * 0.76, 66);
  fill(12, 12, 14);
  textAlign(CENTER);
  textSize(32);
  text("★ 推進器點火成功！你逃出了死亡星域！ ★", width/2, height * 0.07 + 44);

  fill(14, 16, 20, 235);
  stroke(175, 140, 45);
  strokeWeight(4);
  rect(width * 0.15, height * 0.65, width * 0.70, height * 0.24);

  fill(235, 195, 75);
  textSize(26);
  String rankTitle = hasShield ? "【S 級傳奇生還者（高壓護盾無傷逃脫）】" : "【A 級深空極限生還者】";
  text(rankTitle, width/2, height * 0.65 + 48);

  fill(220, 220, 220);
  textSize(21);
  text("通訊員 V-07：「艙門鎖死了……那隻怪物被甩在無盡黑暗裡了……我們活下來了……」", width/2, height * 0.65 + 98);

  fill(150, 155, 160);
  textSize(17);
  text(">> 系統將於數秒後重置，可再次挑戰更高難度... <<", width/2, height * 0.65 + 142);
}

// =========================================================================
// ★ 16x16 高細節像素寫實美術元件（無眼眶血淚異形 / 生還者 / 飛船 / 血鎖） ★
// =========================================================================
void drawRealisticHorrorMonster(float startX, float startY, int pSize) {
  noStroke();
  // 16x16 寫實生物恐怖頭骨異形：
  // 1=暗黑甲殼陰影, 2=腐敗灰紫肌肉, 3=慘白頭骨高光, 4=深陷黑洞眼窩, 5=鮮血/血淚, 6=森白利齒, 7=螢光腐蝕黏液
  int[][] alien = {
    {0,0,0,1,1,1,2,2,2,2,1,1,1,0,0,0},
    {0,0,1,2,2,3,3,3,3,3,3,2,2,1,0,0},
    {0,1,2,3,3,3,2,3,3,2,3,3,3,2,1,0},
    {0,1,2,3,4,4,2,3,3,2,4,4,3,2,1,0},
    {1,2,3,4,4,4,4,2,2,4,4,4,4,3,2,1},
    {1,2,3,4,5,4,4,2,2,4,4,5,4,3,2,1},
    {1,2,2,3,5,3,2,1,1,2,3,5,3,2,2,1},
    {0,1,2,2,5,2,1,4,4,1,2,5,2,2,1,0},
    {0,1,1,2,2,1,4,4,4,4,1,2,2,1,1,0},
    {0,0,1,6,1,6,1,6,6,1,6,1,6,1,0,0},
    {0,0,1,6,5,6,5,4,4,5,6,5,6,1,0,0},
    {0,0,1,4,4,4,4,4,4,4,4,4,4,1,0,0},
    {0,0,1,6,5,6,1,6,6,1,6,5,6,1,0,0},
    {0,0,0,1,2,2,1,7,7,1,2,2,1,0,0,0},
    {0,0,1,2,1,0,0,7,0,7,0,1,2,1,0,0},
    {0,1,1,0,0,0,0,7,0,0,0,0,0,1,1,0}
  };

  for (int r = 0; r < 16; r++) {
    for (int c = 0; c < 16; c++) {
      int code = alien[r][c];
      if (code == 0) continue;
      if (code == 1) fill(18, 14, 20);
      else if (code == 2) fill(58, 42, 52);
      else if (code == 3) fill(168, 162, 155);
      else if (code == 4) fill(4, 2, 4);
      else if (code == 5) fill(175, 10, 18);
      else if (code == 6) fill(235, 230, 215);
      else if (code == 7) fill(95, 185, 45);
      rect(startX + c * pSize, startY + r * pSize, pSize, pSize);
    }
  }
}

void drawRealisticSurvivor(float startX, float startY, int pSize, boolean isPanicking) {
  noStroke();
  float shakeX = isPanicking ? random(-2, 2) : sin(frameCount * 0.15) * 1.5;
  startX += shakeX;

  // 14x14 寫實像素生還者肖像（戴破損頭盔、臉帶傷痕與冷汗）
  // 1=暗灰頭盔殼, 2=金屬高光, 3=蒼白膚色, 4=深色陰影, 5=驚恐眼睛, 6=臉頰血痕, 7=冷汗藍, 8=破舊宇航服
  int[][] survivor = {
    {0,0,0,1,1,1,1,1,1,1,1,0,0,0},
    {0,0,1,2,2,1,1,1,1,2,2,1,0,0},
    {0,1,2,1,1,1,1,1,1,1,1,2,1,0},
    {0,1,1,4,3,3,3,3,3,3,4,1,1,0},
    {0,1,4,3,5,3,3,3,3,5,3,7,1,0},
    {0,1,4,3,3,3,4,4,3,3,6,7,1,0},
    {0,1,4,3,3,6,3,3,3,6,3,4,1,0},
    {0,0,1,4,3,3,4,4,3,3,4,1,0,0},
    {0,0,0,1,4,3,3,3,3,4,1,0,0,0},
    {0,0,8,8,1,1,1,1,1,1,8,8,0,0},
    {0,8,8,2,8,8,6,8,8,2,8,8,8,0},
    {8,8,4,8,8,8,8,8,8,8,4,8,8,8},
    {8,8,4,8,2,8,8,8,2,8,4,8,8,8},
    {8,8,4,8,8,8,8,8,8,8,4,8,8,8}
  };

  if (gameState == 2 || isPanicking) {
    // 驚恐張大嘴巴
    survivor[7][6] = 4;
    survivor[7][7] = 4;
    survivor[8][6] = 4;
    survivor[8][7] = 4;
  }

  for (int r = 0; r < 14; r++) {
    for (int c = 0; c < 14; c++) {
      int code = survivor[r][c];
      if (code == 0) continue;
      if (code == 1) fill(45, 50, 56);
      else if (code == 2) fill(115, 125, 132);
      else if (code == 3) fill(198, 165, 142);
      else if (code == 4) fill(28, 22, 22);
      else if (code == 5) fill(gameState == 2 ? color(220, 40, 45) : color(235, 240, 245));
      else if (code == 6) fill(165, 18, 24);
      else if (code == 7) fill(90, 175, 210);
      else if (code == 8) fill(62, 68, 58);
      rect(startX + c * pSize, startY + r * pSize, pSize, pSize);
    }
  }
}

void drawRealisticSpaceship(float startX, float startY, int pSize, boolean isLocked) {
  noStroke();
  int[][] ship = {
    {0,0,0,0,0,0,0,1,1,0,0,0,0,0,0,0},
    {0,0,0,0,0,0,1,2,2,1,0,0,0,0,0,0},
    {0,0,0,0,0,1,2,3,3,2,1,0,0,0,0,0},
    {0,0,0,0,1,2,3,3,3,3,2,1,0,0,0,0},
    {0,0,0,1,2,2,2,2,2,2,2,2,1,0,0,0},
    {0,0,1,2,1,2,2,2,2,2,2,1,2,1,0,0},
    {0,1,2,4,1,2,2,2,2,2,2,1,4,2,1,0},
    {1,2,2,4,1,2,2,2,2,2,2,1,4,2,2,1},
    {1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1},
    {0,0,0,0,0,5,5,0,0,5,5,0,0,0,0,0}
  };
  for (int r = 0; r < 10; r++) {
    for (int c = 0; c < 16; c++) {
      int code = ship[r][c];
      if (code == 0) continue;
      if (code == 1) fill(42, 46, 52);
      else if (code == 2) fill(118, 124, 130);
      else if (code == 3) fill(35, 65, 78);
      else if (code == 4) fill(isLocked ? color(185, 20, 30) : color(225, 175, 45));
      else if (code == 5) fill(isLocked ? color(30) : color(235, 110, 20));
      rect(startX + c * pSize, startY + r * pSize, pSize, pSize);
    }
  }
}

void drawRealisticBloodyLock(float startX, float startY, int pSize) {
  noStroke();
  int[][] lockIcon = {
    {0,0,1,1,1,1,1,1,0,0},
    {0,1,2,0,0,0,0,2,1,0},
    {0,1,2,0,0,0,0,2,1,0},
    {1,2,2,2,2,2,2,2,2,1},
    {1,2,3,2,4,4,2,2,3,1},
    {1,2,3,2,4,4,2,2,3,1},
    {1,2,2,2,4,4,2,2,2,1},
    {1,1,3,1,1,1,1,3,1,1},
    {0,0,3,0,0,0,0,3,0,0}
  };
  for (int r = 0; r < 9; r++) {
    for (int c = 0; c < 10; c++) {
      int code = lockIcon[r][c];
      if (code == 0) continue;
      if (code == 1) fill(45, 42, 40);
      else if (code == 2) fill(110, 102, 95);
      else if (code == 3) fill(175, 12, 20);
      else if (code == 4) fill(10, 8, 8);
      rect(startX + c * pSize, startY + r * pSize, pSize, pSize);
    }
  }
}

// =========================================================================
// ★ 寫實恐怖主遊戲 HUD 與生物神經節點介面（全螢幕動態縮放） ★
// =========================================================================
void drawHorrorHudFrame(int level) {
  float m = 28;
  // 生鏽粗鐵框與內嵌螺絲釘
  noFill();
  stroke(hasShield ? color(215, 175, 45) : color(75, 80, 85));
  strokeWeight(hasShield ? 6 : 4);
  rect(m, m, width - m * 2, height - m * 2);

  stroke(25, 28, 30);
  strokeWeight(2);
  rect(m + 6, m + 6, width - (m + 6) * 2, height - (m + 6) * 2);

  // 頂部狀態資訊列
  fill(170, 175, 180);
  textAlign(LEFT);
  textSize(16);
  text(">> " + statusMsg, m + 28, m + 36);

  textAlign(RIGHT);
  String shieldTag = hasShield ? "【高壓電網護盾:啟動】" : "【護盾:未啟動】";
  String audioTag = soundEnabled ? "音訊:開啟" : "音訊:靜音";
  text(shieldTag + "  |  危險度: LV." + level + "  |  速度:" + speedLevel + "  |  " + audioTag + "  [ESC 退出全螢幕]", width - m - 28, m + 36);

  // 主標題（帶血紅陰影）
  textAlign(CENTER);
  textSize(38);
  fill(145, 12, 18, 160);
  text("冥河號逃生艙 // 生物神經鎖破解終端", width/2 + 3, height * 0.13 + 3);
  fill(225, 220, 210, flickerAlpha);
  text("冥河號逃生艙 // 生物神經鎖破解終端", width/2, height * 0.13);
}

void drawHorrorStatusPanels() {
  float panelW = width * 0.28;
  float panelH = 82;
  float panelY = height * 0.17;
  float leftX = width * 0.18;
  float rightX = width - leftX - panelW;

  // 左框：已破解層數
  fill(14, 16, 19, 220);
  stroke(85, 90, 95);
  strokeWeight(3);
  rect(leftX, panelY, panelW, panelH);

  fill(160, 165, 170);
  textAlign(LEFT);
  textSize(16);
  text("安全鎖解除進度（目標 10 層）", leftX + 20, panelY + 28);
  fill(225, 180, 45);
  textSize(36);
  text(nf(score, 2) + " / 10 層", leftX + 20, panelY + 68);

  // 右框：最高生還紀錄
  fill(14, 16, 19, 220);
  stroke(85, 90, 95);
  rect(rightX, panelY, panelW, panelH);

  fill(160, 165, 170);
  textAlign(LEFT);
  textSize(16);
  text("最高生還紀錄 // MAX RECORD", rightX + 20, panelY + 28);
  fill(210, 215, 220);
  textSize(36);
  text(nf(highScore, 2) + " 層", rightX + 20, panelY + 68);
}

int drawBioNeuralNodes() {
  float totalSpan = width * 0.76;
  float startX = (width - totalSpan) / 2.0;
  float spacing = totalSpan / 8.0;
  float y = height * 0.46;
  int activeTargets = 0;

  // 粗重鏽蝕高壓電纜線
  stroke(45, 48, 52);
  strokeWeight(12);
  line(startX, y, startX + 8 * spacing, y);
  stroke(95, 25, 30, 140);
  strokeWeight(4);
  line(startX, y, startX + 8 * spacing, y);

  for (int i = 0; i < 9; i++) {
    float x = startX + i * spacing;
    boolean isTarget = (i == targetPos1) || 
                       (targetPos2 >= 0 && i == targetPos2) || 
                       (targetPos3 >= 0 && i == targetPos3);
    boolean isVirus = (virusPos >= 0 && i == virusPos);
    if (isTarget) activeTargets++;

    // 繪製寫實像素風格生物神經節點（方形外殼＋內部電弧/血肉核心）
    int nodeSize = int(min(spacing * 0.62, 74));

    if (i == currentPos) {
      // 當前高壓電弧光點（冷白電光）
      fill(200, 235, 255, 55);
      noStroke();
      rect(x - nodeSize * 0.7, y - nodeSize * 0.7, nodeSize * 1.4, nodeSize * 1.4);
      stroke(220, 245, 255);
      strokeWeight(4);
      fill(175, 225, 255);
    } else if (isVirus) {
      // 紅色寄生蟲卵陷阱
      fill(180, 10, 20, 70);
      noStroke();
      rect(x - nodeSize * 0.65, y - nodeSize * 0.65, nodeSize * 1.3, nodeSize * 1.3);
      stroke(215, 25, 35);
      strokeWeight(4);
      fill(145, 12, 20);
    } else if (isTarget) {
      // 黃色生鏽安全鎖目標點
      fill(225, 175, 35, 50);
      noStroke();
      rect(x - nodeSize * 0.65, y - nodeSize * 0.65, nodeSize * 1.3, nodeSize * 1.3);
      stroke(230, 180, 40);
      strokeWeight(4);
      fill(185, 140, 25);
    } else {
      stroke(65, 70, 75);
      strokeWeight(3);
      fill(20, 22, 26);
    }

    rect(x - nodeSize/2.0, y - nodeSize/2.0, nodeSize, nodeSize);

    // 內部機械準星或寄生蟲叉記號
    if (isVirus && i != currentPos) {
      stroke(245, 220, 220);
      strokeWeight(3);
      line(x - 14, y - 14, x + 14, y + 14);
      line(x + 14, y - 14, x - 14, y + 14);
    } else if (isTarget && i != currentPos) {
      stroke(255, 245, 200);
      strokeWeight(2.5);
      line(x - 16, y, x + 16, y);
      line(x, y - 16, x, y + 16);
    }

    fill(isVirus ? color(215, 45, 55) : color(145, 150, 155));
    textAlign(CENTER);
    textSize(14);
    text(isVirus ? "【寄生卵】" : ("神經鎖 0" + (i + 1)), x, y + nodeSize * 0.85);
  }
  return activeTargets;
}

void drawSurvivorAndDialogue(int activeTargets) {
  float boxX = width * 0.10;
  float boxY = height * 0.62;
  float boxW = width * 0.80;
  float boxH = height * 0.28;

  // 生鏽鐵皮通訊終端框
  fill(14, 15, 18, 240);
  stroke(gameState == 2 ? color(190, 20, 30) : color(85, 90, 95));
  strokeWeight(4);
  rect(boxX, boxY, boxW, boxH);

  // 左側生還者 V-07 寫實像素頭像框
  float portraitSize = boxH - 36;
  fill(8, 9, 11);
  stroke(75, 80, 85);
  strokeWeight(3);
  rect(boxX + 18, boxY + 18, portraitSize, portraitSize);

  int pScale = max(8, int(portraitSize / 16));
  drawRealisticSurvivor(boxX + 18 + (portraitSize - 14 * pScale)/2.0, boxY + 18 + (portraitSize - 14 * pScale)/2.0, pScale, gameState == 2);

  float textStartX = boxX + portraitSize + 48;
  
  textAlign(LEFT);
  textSize(19);
  if (shieldBreakFlash > 0) {
    fill(230, 185, 45);
    text("【通訊員 V-07 // 高壓護盾燒毀抵銷失誤！】", textStartX, boxY + boxH * 0.24);
  } else if (gameState == 1) {
    fill(110, 205, 155);
    text("【通訊員 V-07 // 安全鎖已接通】", textStartX, boxY + boxH * 0.24);
  } else if (gameState == 2) {
    fill(215, 35, 45);
    text("【通訊員 V-07 // 致命警報觸發！】", textStartX, boxY + boxH * 0.24);
  } else {
    fill(175, 180, 185);
    text("【通訊員 V-07 // 艙內緊急對講機】", textStartX, boxY + boxH * 0.24);
  }

  // 主台詞
  if (shieldBreakFlash > 0) {
    fill(240, 205, 80);
  } else if (gameState == 1) {
    fill(195, 235, 210);
  } else if (gameState == 2) {
    fill(235, 95, 100);
  } else {
    fill(235, 230, 220);
  }
  textSize(25);
  text("「" + currentDialogue + "」", textStartX, boxY + boxH * 0.54);

  // 底部操作提示
  fill(140, 145, 150);
  textSize(17);
  if (gameState == 1) {
    if (activeTargets > 0) {
      text(">> 成功燒斷一處接點！還剩 " + activeTargets + " 處黃色鎖點，別停下來！", textStartX, boxY + boxH * 0.82);
    } else {
      text(">> 該層安全鎖全數解除！距離逃出生天還剩 " + (10 - score) + " 層！", textStartX, boxY + boxH * 0.82);
    }
  } else if (gameState == 2) {
    text(">> 電路短路發出巨響！系統正在強制重啟安全鎖...", textStartX, boxY + boxH * 0.82);
  } else {
    if (virusPos >= 0) {
      text(">> 警告：發現【紅色寄生卵】，絕對不要在紅叉亮起時按下搖桿！", textStartX, boxY + boxH * 0.82);
    } else if (activeTargets > 1) {
      text(">> 多重神經鎖：請依序消除場上所有 " + activeTargets + " 處黃色安全鎖！", textStartX, boxY + boxH * 0.82);
    } else {
      text(">> 操作提示：冷白電光經過黃色安全鎖時，立刻按下搖桿！", textStartX, boxY + boxH * 0.82);
    }
  }
}

// =========================================================================
// ★ 寫實恐怖後製濾鏡：監視器掃描線 ＋ 四周窒息暗角 (Vignette) ★
// =========================================================================
void drawHorrorPostProcessing() {
  // 1. 監視器老舊掃描線
  stroke(0, 0, 0, 55);
  strokeWeight(1);
  for (int y = 0; y < height; y += 3) line(0, y, width, y);
  
  noStroke();
  fill(255, 255, 255, 8);
  rect(0, scanlineY, width, 14);
  scanlineY += 2.2;
  if (scanlineY > height) scanlineY = 0;

  // 2. 四周窒息壓迫暗角（隨分數越高暗角越深）
  int level = (score / 2) + 1;
  int layers = 14;
  noFill();
  for (int i = 0; i < layers; i++) {
    float alphaVal = map(i, 0, layers, 165 + level * 10, 0);
    stroke(0, 0, 0, constrain(alphaVal, 0, 230));
    strokeWeight(18);
    rect(i * 12, i * 10, width - i * 24, height - i * 20);
  }
}

// =========================================================================
// ★ 管理者控制台（恐怖監視終端風格） ★
// =========================================================================
void drawHorrorAdminScreen() {
  background(8, 9, 11);
  image(grungeLayer, 0, 0);

  float mX = width * 0.14;
  float mY = height * 0.12;
  float mW = width - mX * 2;
  float mH = height - mY * 2;

  fill(12, 14, 17, 240);
  stroke(165, 20, 28);
  strokeWeight(4);
  rect(mX, mY, mW, mH);
  
  fill(145, 16, 24);
  noStroke();
  rect(mX, mY, mW, 64);
  
  fill(235, 225, 215);
  textAlign(CENTER);
  textSize(28);
  text("// 最高權限覆寫：飛船緊急維生控制台 //", width/2, mY + 42);

  textSize(28);
  if (adminCursor == 0) {
    fill(235, 185, 45);
    text(">> [ 電弧脈衝速度 (01 - 10) ] :   < 第 " + nf(speedLevel, 2) + " 級 >", width/2, mY + mH * 0.34);
  } else {
    fill(110, 115, 120);
    text("   [ 電弧脈衝速度 (01 - 10) ] :     第 " + nf(speedLevel, 2) + " 級", width/2, mY + mH * 0.34);
  }

  if (adminCursor == 1) {
    fill(235, 185, 45);
    text(">> [ 安全鎖定數量 (01 - 03) ] :   < 0" + targetCount + " 處 >", width/2, mY + mH * 0.49);
  } else {
    fill(110, 115, 120);
    text("   [ 安全鎖定數量 (01 - 03) ] :     0" + targetCount + " 處", width/2, mY + mH * 0.49);
  }

  String soundLabel = soundEnabled ? "開啟 (ON)" : "靜音 (OFF)";
  if (adminCursor == 2) {
    fill(235, 185, 45);
    text(">> [ 恐怖音訊與警報開關 ] :   < " + soundLabel + " >", width/2, mY + mH * 0.64);
  } else {
    fill(110, 115, 120);
    text("   [ 恐怖音訊與警報開關 ] :     " + soundLabel, width/2, mY + mH * 0.64);
  }

  fill(175, 180, 185);
  textSize(19);
  text("搖桿【上 / 下】：切換調整項目   |   搖桿【左 / 右】：調整數值 / 切換開關", width/2, mY + mH * 0.81);
  
  fill(215, 45, 50);
  textSize(23);
  text("[ 按下搖桿中央按鈕，立即寫入設定並返回逃生艙！ ]", width/2, mY + mH * 0.91);
}

void serialEvent(Serial myPort) {
  String inString = myPort.readStringUntil('\n');
  if (inString != null) {
    inString = trim(inString);
    int[] data = int(split(inString, ','));
    if (data.length == 12) {
      currentPos = data[0];
      score = data[1];
      gameState = data[2];
      targetPos1 = data[3];
      targetPos2 = data[4];
      targetPos3 = data[5];
      speedLevel = data[6];
      adminCursor = data[7];
      targetCount = data[8];
      soundEnabled = (data[9] == 1);
      virusPos = data[10];
      hasShield = (data[11] == 1);
      
      if (score > highScore && gameState != 3) {
        highScore = score;
      }
    }
  }
}
