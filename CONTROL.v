//
//
//
`default_nettype none

module CONTROL (
  input   wire          I_RESET,
  input   wire          I_CLK,
  // プッシュボタン入力
  input   wire          I_BTNU,
  input   wire          I_BTNL,
  input   wire          I_BTNC,
  input   wire          I_BTNR,
  input   wire          I_BTND,
  input   wire          I_SW1,
  input   wire          I_SW2,
  input   wire          I_SW3,
  input   wire          I_SW4,
  // 7SEG LED出力
  output  wire  [3:0]   O_LED7SEG3,
  output  wire  [3:0]   O_LED7SEG2,
  output  wire  [3:0]   O_LED7SEG1,
  output  wire  [3:0]   O_LED7SEG0,
  output  wire  [3:0]   O_LEDDRVEN,
  output  wire  [3:0]   O_LEDDOTS
  ) ;
  reg [1:0] r_btnu_sft, r_btnl_sft, r_btnc_sft, r_btnr_sft, r_btnd_sft;
  reg s_btnu_push, s_btnl_push, s_btnc_push, s_btnr_push, s_btnd_push;
  
  localparam IDLE      = 4'b0000;
  localparam SET3      = 4'b0001;
  localparam SET2      = 4'b0010;
  localparam SET1      = 4'b0011;
  localparam SET0      = 4'b0100;
  localparam COUNT     = 4'b0101;
  localparam DOWNCOUNT = 4'b0110;
  localparam GRAY      = 4'b0111;
  localparam JOHNSON   = 4'b1000;
  localparam SLOT      = 4'b1001;
  
  localparam CLK_HZ    = 390625;           // I_CLKの周波数 [Hz]
  localparam threshold = CLK_HZ / 2  - 1;  // 0.5秒となるクロック数（0から数えるので-1）
  localparam FAST_TH   = CLK_HZ / 10 - 1;  // 0.1秒となるクロック数（0から数えるので-1）
  
  // SLOTマシン用のサブ状態変数
  localparam S_INIT    = 2'd0; // 初期状態
  localparam S_SPIN    = 2'd1; // スピン状態
  localparam S_WIN     = 2'd2; // 当たり状態
  localparam S_LOSE    = 2'd3; // 外れ状態
  localparam WIN_TIME  = 6'd29; // 当たり状態の表示時間
  localparam LOSE_TIME = 6'd3; // 外れ状態の表示時間
  
  reg [1:0] slot_phase; // SLOTマシンのサブ状態変数
  reg [1:0] slot_pos;   // SLOTマシンの停止桁位置
  reg [5:0] slot_timer; // SLOTマシンの当たり/外れ状態の表示時間カウンタ 
  reg [15:0] fast_cnt;  // 約0.1秒に分周したカウンタ（当たりの点滅、当たり/外れの表示時間用）
  reg       flash;      // 約0.1秒ごとに反転する信号（当たりの点滅用）
  wire      fast_tick = (fast_cnt == FAST_TH); // 約0.1秒に分周したクロックパルス

  localparam SPIN_SLOW = CLK_HZ / 2 - 1;      // 一番遅い速さ：0.5秒
  reg  [1:0]  spin_speed;                     // 回転速度 0:0.5秒 1:0.25秒 2:0.125秒 3:0.0625秒
  reg  [17:0] spin_cnt;                       // 回転用のカウンタ
  wire [17:0] spin_th = SPIN_SLOW >> spin_speed; // spin_speed bitぶん右シフトして、スピンの速度を変える
  wire        spin_tick = (spin_cnt >= spin_th); // 回転のタイミング
  
  reg [3:0] state; // 状態変数
  
  reg [3:0] LED3, LED2, LED1, LED0;
  reg [3:0] LEDDRV, LEDDOT;
  
  reg [17:0] counter; // 2^18-1=262,143まで表現可能
  reg reverse;

  reg [3:0] gray_counter;

  reg [3:0] johnson_counter;

  // スイッチの同期化（2段FF、メタスタビリティ対策）
  reg [3:0] r_sw_d1, r_sw_d2;
  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      r_sw_d1 <= 4'b0;
      r_sw_d2 <= 4'b0;
    end else begin
      r_sw_d1 <= {I_SW4, I_SW3, I_SW2, I_SW1};
      r_sw_d2 <= r_sw_d1;
    end
  end
  wire s_sw1 = r_sw_d2[0];
  wire s_sw2 = r_sw_d2[1];
  wire s_sw3 = r_sw_d2[2];
  wire s_sw4 = r_sw_d2[3];

  // バイナリからグレイコードへの変換
  function [15:0] binary_to_gray;
    input [3:0] binary;
    begin
      binary_to_gray = 16'b0; // 既定値
      binary_to_gray[12] = binary[3];
      binary_to_gray[8] = binary[3] ^ binary[2];
      binary_to_gray[4] = binary[2] ^ binary[1]; // 4bitずつずれているので
      binary_to_gray[0] = binary[1] ^ binary[0];
    end
  endfunction
  
  // プッシュスイッチイベント検出（チャタリング除去はBTN.v）
  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
        r_btnu_sft <= 2'b00;
        s_btnu_push <= 1'b0;
    end else begin
        r_btnu_sft <= {r_btnu_sft[0], I_BTNU};
        s_btnu_push <= (r_btnu_sft == 2'b01);
    end
  end

  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
        r_btnl_sft <= 2'b00;
        s_btnl_push <= 1'b0;
    end else begin
        r_btnl_sft <= {r_btnl_sft[0], I_BTNL};
        s_btnl_push <= (r_btnl_sft == 2'b01);
    end
  end

  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      r_btnc_sft <= 2'b00;
      s_btnc_push <= 1'b0;
    end else begin
      r_btnc_sft <= {r_btnc_sft[0], I_BTNC};
      s_btnc_push <= (r_btnc_sft == 2'b01);
    end
  end

  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      r_btnr_sft <= 2'b00;
      s_btnr_push <= 1'b0;
    end else begin
      r_btnr_sft <= {r_btnr_sft[0], I_BTNR};
      s_btnr_push <= (r_btnr_sft == 2'b01);
    end
  end

  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      r_btnd_sft <= 2'b00;
      s_btnd_push <= 1'b0;
    end else begin
      r_btnd_sft <= {r_btnd_sft[0], I_BTND};
      s_btnd_push <= (r_btnd_sft == 2'b01);
    end
  end

  // 状態遷移
  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      state <= IDLE;
    end else begin
      case (state) 
      IDLE: if (s_btnc_push) state <= SET3;
            else if (s_sw1) state <= GRAY;
            else if (s_sw2) state <= JOHNSON;
            else if (s_sw3) state <= DOWNCOUNT;
            else if (s_sw4) state <= SLOT;
      SET3: if (s_btnc_push) state <= COUNT;
            else if (s_btnr_push) state <= SET2;
      SET2: if (s_btnc_push) state <= COUNT;
            else if (s_btnl_push) state <= SET3;
            else if (s_btnr_push) state <= SET1;
      SET1: if (s_btnc_push) state <= COUNT;
            else if (s_btnl_push) state <= SET2;
            else if (s_btnr_push) state <= SET0;
      SET0: if (s_btnc_push) state <= COUNT;
            else if (s_btnl_push) state <= SET1;
      COUNT: if (s_btnc_push) state <= IDLE;
      DOWNCOUNT: if (!s_sw3) state <= IDLE;
      GRAY: if (!s_sw1) state <= IDLE;
      JOHNSON: if (!s_sw2) state <= IDLE;
      SLOT: if (!s_sw4) state <= IDLE;
      default: state <= IDLE; // cur_state=未定義のとき
    endcase
    end
  end

  // 各状態における入力に対する動作
  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      LED3 <= 4'b0000;
      LED2 <= 4'b0000;
      LED1 <= 4'b0000;
      LED0 <= 4'b0000;
      gray_counter <= 4'b0000;
      johnson_counter <= 4'b0000;
      slot_phase <= S_INIT;
      slot_pos <= 2'd3;
      slot_timer <= 6'd0;
    end else 
    begin
      case (state)
        IDLE: begin
          slot_phase <= S_INIT;
        end
        SET3: begin
          if (s_btnu_push && LED3 < 4'd9) LED3 <= LED3 + 4'd1; // カウントアップ
          else if (s_btnd_push && LED3 > 4'd0) LED3 <= LED3 - 4'd1; // カウントダウン
        end
        SET2: begin
          if (s_btnu_push && LED2 < 4'd9) LED2 <= LED2 + 4'd1; 
          else if (s_btnd_push && LED2 > 4'd0) LED2 <= LED2 - 4'd1; 
        end
        SET1: begin
          if (s_btnu_push && LED1 < 4'd9) LED1 <= LED1 + 4'd1;
          else if (s_btnd_push && LED1 > 4'd0) LED1 <= LED1 - 4'd1;
        end
        SET0: begin
          if (s_btnu_push && LED0 < 4'd9) LED0 <= LED0 + 4'd1;
          else if (s_btnd_push && LED0 > 4'd0) LED0 <= LED0 - 4'd1;
        end
        
        COUNT: begin // アップカウンタ
        if (counter == threshold) begin
          LED0 <= (LED0 == 4'd9) ? 4'd0 : LED0 + 4'd1;
          if (LED0 == 4'd9) 
            LED1 <= (LED1 == 4'd9) ? 4'd0 : LED1 + 4'd1;
          if (LED0 == 4'd9 && LED1 == 4'd9)
            LED2 <= (LED2 == 4'd9) ? 4'd0 : LED2 + 4'd1;
          if (LED0 == 4'd9 && LED1 == 4'd9 && LED2 == 4'd9)
            LED3 <= (LED3 == 4'd9) ? 4'd0 : LED3 + 4'd1;
        end
        end
        DOWNCOUNT: begin // ダウンカウンタ
        if (counter == threshold) begin
          LED0 <= (LED0 == 4'd0) ? 4'd9 : LED0 - 4'd1;
          if (LED0 == 4'd0)
            LED1 <= (LED1 == 4'd0) ? 4'd9 : LED1 - 4'd1;
          if (LED0 == 4'd0 && LED1 == 4'd0)
            LED2 <= (LED2 == 4'd0) ? 4'd9 : LED2 - 4'd1;
          if (LED0 == 4'd0 && LED1 == 4'd0 && LED2 == 4'd0)
            LED3 <= (LED3 == 4'd0) ? 4'd9 : LED3 - 4'd1;
        end
        end
        GRAY: begin // グレイコードカウンタ
          if (counter == threshold)
            gray_counter <= (gray_counter != 4'd15) ? gray_counter + 1'b1 : 4'b0;
          // 0.5秒ごとではなく毎クロック表示する
          {LED3, LED2, LED1, LED0} <= binary_to_gray(gray_counter);
        end
        JOHNSON: begin // ジョンソンカウンタ
          if (counter == threshold)
            johnson_counter <= {johnson_counter[2:0], ~johnson_counter[3]};
          LED3 <= johnson_counter[3];
          LED2 <= johnson_counter[2];
          LED1 <= johnson_counter[1];
          LED0 <= johnson_counter[0];
        end         
        SLOT: begin // スロットマシン
          case (slot_phase)
            S_INIT: begin
              LED3 <= 4'd0;
              LED2 <= 4'd3;
              LED1 <= 4'd6;
              LED0 <= 4'd9;
              slot_pos <= 2'd3;
              slot_timer <= 6'd0;
              slot_phase <= S_SPIN;
            end
            S_SPIN: begin
              if(spin_tick && !s_btnc_push) begin
                // まだ止まっていない桁だけ回す
                if (slot_pos >= 2'd3) LED3 <= (LED3 == 4'd9) ? 4'd0 : LED3 + 4'd1;
                if (slot_pos >= 2'd2) LED2 <= (LED2 == 4'd9) ? 4'd0 : LED2 + 4'd1;
                if (slot_pos >= 2'd1) LED1 <= (LED1 == 4'd9) ? 4'd0 : LED1 + 4'd1;
                LED0 <= (LED0 == 4'd9) ? 4'd0 : LED0 + 4'd1;
              end
              if (s_btnc_push) begin
                if (slot_pos == 2'd0) begin
                  slot_timer <= 6'd0;
                  if (LED3 == LED2 && LED2 == LED1 && LED1 == LED0) begin
                    slot_phase <= S_WIN;
                  end else begin
                    slot_phase <= S_LOSE;
                  end
                end else begin
                  slot_pos <= slot_pos - 2'd1;
                end
              end
            end
            S_WIN: begin
              if (fast_tick) begin
                if (slot_timer == WIN_TIME) slot_phase <= S_INIT;
                else slot_timer <= slot_timer + 6'd1;
              end
            end
            S_LOSE: begin
              if (fast_tick) begin
                if (slot_timer == LOSE_TIME) slot_phase <= S_INIT;
                else slot_timer <= slot_timer + 6'd1;
              end
            end
          endcase
        end
      endcase
    end
  end
  
  // 約0.5秒に分周したカウンタ
  always @ (posedge I_CLK or posedge I_RESET)
  begin
    if (I_RESET)
    begin
        counter <= 18'b0;
        reverse <= 1'b0;
    end else
        if (counter == threshold)
        begin
            reverse <= ~reverse; // 反転信号用
            counter <= 18'b0;
        end else begin
            counter <= counter + 1'b1;
        end        
  end

  // 約0.1秒に分周したカウンタ
  always @ (posedge I_CLK or posedge I_RESET)
  begin
    if (I_RESET) begin
      fast_cnt <= 16'b0;
      flash <= 1'b0;
    end else if (fast_tick) begin
      fast_cnt <= 16'b0;
      flash <= ~flash;
    end else begin
      fast_cnt <= fast_cnt + 1'b1;
    end
  end

  // スロットの回転速度の制御（上ボタンで速く、下ボタンで遅く）
  always @ (posedge I_CLK or posedge I_RESET) begin
    if (I_RESET) begin
      spin_cnt   <= 18'd0;
      spin_speed <= 2'd1;                      // 初期値：0.25秒
    end else begin
      spin_cnt <= spin_tick ? 18'd0 : spin_cnt + 18'd1;
      if (state == SLOT) begin
        if (s_btnu_push && spin_speed != 2'd3)      spin_speed <= spin_speed + 2'd1;
        else if (s_btnd_push && spin_speed != 2'd0) spin_speed <= spin_speed - 2'd1;
      end
    end
  end 

  // O_LEDDOTSの実装, 数字の下のドットの制御
  // SET中: 全点灯 / SLOT中: 当たりで点滅、回転中は止める桁を表示 / それ以外: 消灯
  always @ (posedge I_CLK or posedge I_RESET)
  begin
    if (I_RESET)
        LEDDOT <= 4'b0000;
    else if (state == SET3 || state == SET2 || state == SET1 || state == SET0)
        LEDDOT <= 4'b1111;
    else if (state == SLOT) begin
        if (slot_phase == S_WIN)
            LEDDOT <= {4{flash}};
        else if (slot_phase == S_SPIN)
            LEDDOT <= 4'b0001 << slot_pos;
        else
            LEDDOT <= 4'b0000;
    end else
        LEDDOT <= 4'b0000;
  end
  
  // O_LEDDRVENの実装  
  always @ (posedge I_CLK or posedge I_RESET)
  begin
    if (I_RESET)
        LEDDRV <= 4'b0000;
    else begin
        case (state)
          SET3: begin
            LEDDRV[3] <= 1'b1;
            LEDDRV[2] <= reverse;
            LEDDRV[1] <= reverse;
            LEDDRV[0] <= reverse;
          end
          SET2: begin
            LEDDRV[3] <= reverse;
            LEDDRV[2] <= 1'b1;
            LEDDRV[1] <= reverse;
            LEDDRV[0] <= reverse;
          end
          SET1: begin
            LEDDRV[3] <= reverse;
            LEDDRV[2] <= reverse;
            LEDDRV[1] <= 1'b1;
            LEDDRV[0] <= reverse;
          end
          SET0: begin
            LEDDRV[3] <= reverse;
            LEDDRV[2] <= reverse;
            LEDDRV[1] <= reverse;
            LEDDRV[0] <= 1'b1;
          end
          SLOT: begin
            if (slot_phase == S_WIN)
              LEDDRV <= 4'b1010 ^ {4{flash}};
            else
              LEDDRV <= 4'b1111;
          end
          default: LEDDRV <= 4'b1111; // IDLE, COUNT, DOWNCOUNT, GRAY, JOHNSON, 未定義の状態
        endcase
        end   
  end

  // レジスタ信号からワイヤ信号への伝達
  assign O_LED7SEG3 = LED3;
  assign O_LED7SEG2 = LED2;
  assign O_LED7SEG1 = LED1;
  assign O_LED7SEG0 = LED0;
  assign O_LEDDOTS  = LEDDOT;
  assign O_LEDDRVEN = LEDDRV;
endmodule

`default_nettype wire
