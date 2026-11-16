//week11-01-arduino-joystick-analogread-a0-a1
//要把joystick的a0 a1接起來 讀資料 很吵的輸出聲音

void setup() {
  // put your setup code here, to run once:

}

void loop() {
  // put your main code here, to run repeatedly:
   int x = analogRead(A0); //讀入x座標
   int y = analogRead(A1);//讀入y座標
   tone(8, x); //會把x 值 直接很吵的輸出
   //如果太吵 想暫時停止 把 makeruno 的跳針 往左推
}
