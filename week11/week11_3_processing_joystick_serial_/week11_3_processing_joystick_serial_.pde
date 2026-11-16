//week11-3-processing-joystick-serial-
//咬把arduino的資料 用usb讀入(記得關arduino序列埠監控視窗
import processing.serial.*; //
Serial myPort;
void setup(){
  size(512, 512);
  myPort = new Serial( this, "COM3", 9600);
}
int x = 0,  y = 0, sw = 0;
void draw(){
  background(255);
  if(myPort.available() >= 3){//亂碼 u\d
    x = (int)myPort.read();
    y = (int)myPort.read();
    sw = (int)myPort.read();
    //myPort.read();
  }
  ellipse( x+256, y+256, 8, 8);
}
