; O instalador do Windows. Só para o usuário que instala: não pede senha de administrador.
; Põe o lançador no computador, com ícones e com a desinstalação em Configurações > Aplicativos. O lançador baixa e atualiza o jogo.
; Montado por ferramentas/lancar.sh:  makensis -DVERSAO=0.16.5 -DDE=<pasta com o lançador e as licenças> -DRAIZ=<repositório> -DSAIDA=<arquivo.exe>
Unicode true
SetCompressor /SOLID lzma
RequestExecutionLevel user
ManifestDPIAware true
!include MUI2.nsh
!include LogicLib.nsh
!include FileFunc.nsh
!include x64.nsh

!define NOME "Whey to a Million"
!define EXE "WheyToAMillion-Lancador.exe"
!define CHAVE "Software\Microsoft\Windows\CurrentVersion\Uninstall\WheyToAMillion"
Name "${NOME}"
OutFile "${SAIDA}"
InstallDir "$LOCALAPPDATA\Programs\WheyToAMillion"
BrandingText "${NOME} ${VERSAO}"
VIProductVersion "${VERSAO}.0"
VIAddVersionKey /LANG=1046 ProductName "${NOME}"
VIAddVersionKey /LANG=1046 FileDescription "Instalador de ${NOME}"
VIAddVersionKey /LANG=1046 FileVersion "${VERSAO}"
VIAddVersionKey /LANG=1046 ProductVersion "${VERSAO}"
VIAddVersionKey /LANG=1046 LegalCopyright "${NOME}"

!define MUI_ICON "${RAIZ}/ferramentas/exportar/vaca.ico"
!define MUI_UNICON "${RAIZ}/ferramentas/exportar/vaca.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${RAIZ}/ferramentas/instalador/lado.bmp"
!define MUI_WELCOMEPAGE_TITLE "Instalar ${NOME}"
!define MUI_WELCOMEPAGE_TEXT "Clique em Instalar. Leva menos de um minuto e não pede senha.$\r$\n$\r$\nDepois, o lançador abre, você entra na sua conta e ele baixa o jogo. Ele também mantém o jogo sempre na versão mais nova.$\r$\n$\r$\nPara desinstalar: Configurações do Windows, Aplicativos, ${NOME}."
!define MUI_FINISHPAGE_TITLE "Tudo instalado"
!define MUI_FINISHPAGE_TEXT "O jogo está no menu Iniciar, com o ícone da vaquinha."
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Abrir agora"
!define MUI_FINISHPAGE_SHOWREADME ""
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Pôr o ícone na Área de Trabalho"
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION naMesa
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "PortugueseBR"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "O jogo precisa do Windows de 64 bits." /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

Function naMesa
  CreateShortcut "$DESKTOP\${NOME}.lnk" "$INSTDIR\${EXE}"
FunctionEnd

Section
  SetOutPath "$INSTDIR"
  File "${DE}/${EXE}"
  SetOutPath "$INSTDIR\licencas"
  File "${DE}/licencas/*.txt"
  SetOutPath "$INSTDIR"
  WriteUninstaller "$INSTDIR\Desinstalar.exe"
  CreateShortcut "$SMPROGRAMS\${NOME}.lnk" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${CHAVE}" DisplayName "${NOME}"
  WriteRegStr HKCU "${CHAVE}" DisplayVersion "${VERSAO}"
  WriteRegStr HKCU "${CHAVE}" Publisher "${NOME}"
  WriteRegStr HKCU "${CHAVE}" DisplayIcon "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${CHAVE}" InstallLocation "$INSTDIR"
  WriteRegStr HKCU "${CHAVE}" UninstallString '"$INSTDIR\Desinstalar.exe"'
  WriteRegStr HKCU "${CHAVE}" QuietUninstallString '"$INSTDIR\Desinstalar.exe" /S'
  WriteRegDWORD HKCU "${CHAVE}" NoModify 1
  WriteRegDWORD HKCU "${CHAVE}" NoRepair 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntOp $0 $0 + 110000      ; o jogo que o lançador baixa
  WriteRegDWORD HKCU "${CHAVE}" EstimatedSize $0
SectionEnd

; Um programa aberto não pode ser apagado. O lançador que chamou a desinstalação leva um instante para fechar, então espera um pouco.
!macro fechado ARQUIVO
  StrCpy $1 0
  ${DoWhile} ${FileExists} "${ARQUIVO}"
    ClearErrors
    FileOpen $0 "${ARQUIVO}" a
    ${IfNot} ${Errors}
      FileClose $0
      ${ExitDo}
    ${EndIf}
    IntOp $1 $1 + 1
    ${If} $1 > 20
      MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "${NOME} está aberto. Feche o jogo e o lançador e tente de novo." /SD IDCANCEL IDRETRY +2
      Abort "Nada foi removido."
      StrCpy $1 0
    ${EndIf}
    Sleep 250
  ${Loop}
!macroend

Section Uninstall
  !insertmacro fechado "$APPDATA\WheyToAMillion\jogo\WheyToAMillion.exe"
  !insertmacro fechado "$INSTDIR\${EXE}"
  ; a partida e o cupom só saem se a pessoa pedir
  MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2 "Apagar também a sua partida e o cupom guardado?$\r$\n$\r$\nClique em Não para continuar de onde parou se instalar de novo." /SD IDNO IDNO fica
    RMDir /r "$APPDATA\Godot\app_userdata\Whey to a Million"
    Delete "$APPDATA\WheyToAMillion\instalado.json"
  fica:
  RMDir /r "$APPDATA\WheyToAMillion\jogo"
  RMDir /r "$APPDATA\WheyToAMillion\logs"
  RMDir /r "$APPDATA\WheyToAMillion\shader_cache"
  Delete "$APPDATA\WheyToAMillion\baixando*.*"
  Delete "$APPDATA\WheyToAMillion\ajustes.json"
  Delete "$APPDATA\WheyToAMillion\lancador.pck"
  Delete "$APPDATA\WheyToAMillion\lancador.pck.novo"
  Delete "$APPDATA\WheyToAMillion\lancador.json"
  RMDir "$APPDATA\WheyToAMillion"
  Delete "$DESKTOP\${NOME}.lnk"
  Delete "$SMPROGRAMS\${NOME}.lnk"
  Delete "$INSTDIR\${EXE}"
  Delete "$INSTDIR\licencas\*.txt"
  RMDir "$INSTDIR\licencas"
  Delete "$INSTDIR\Desinstalar.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${CHAVE}"
SectionEnd
