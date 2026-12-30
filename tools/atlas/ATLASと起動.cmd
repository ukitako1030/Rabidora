@echo off
chcp 65001 >nul
setlocal
cd /d "%~dp0"
if not exist "tools\atlas\launch.mjs" cd /d "%~dp0..\.."
echo ラビドラ  /  ATLAS 連携起動
echo 既に起動中の ATLAS を終了してからご利用ください。
echo 実況ボタンを押すと ATLAS に設定した外部 API の料金がかかることがあります。
echo 物語 1～12　EX 13～17　従来の練習区間は P を選択
set "RABIDORA_ROUTE="
set /p RABIDORA_ROUTE="物語・EX は Enter、練習は P を入力してください "
set "RABIDORA_STAGE="
set "RABIDORA_FLAG=--journey="
setlocal enabledelayedexpansion
if /i "!RABIDORA_ROUTE!"=="P" (
  set "RABIDORA_FLAG=--stage="
  echo 練習　起動 1～11　EX 12～16　通信 17～22　動力炉 23～26
)
set /p RABIDORA_STAGE="開始する区間の番号を入力してください（Enter で 1） "
if not defined RABIDORA_STAGE set "RABIDORA_STAGE=1"
set "RABIDORA_ASSIST="
set /p RABIDORA_ASSIST="攻略補助なしは N、従来の補助ありは Enter を入力してください "
set "RABIDORA_AI_FLAG="
if /i "!RABIDORA_ASSIST!"=="N" set "RABIDORA_AI_FLAG=--unassisted"
node "tools\atlas\launch.mjs" --start "!RABIDORA_FLAG!!RABIDORA_STAGE!" !RABIDORA_AI_FLAG!
if errorlevel 1 pause
