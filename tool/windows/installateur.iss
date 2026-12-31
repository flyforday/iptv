; Installateur Windows de Lemaire TV : un double-clic, aucune question.
; Installe pour l'utilisateur seul (pas de droits administrateur) dans un dossier
; où l'app peut se mettre à jour elle-même. Les profils sont ailleurs
; (%APPDATA%\Lemaire) : ni l'installation ni la désinstallation n'y touchent.
; Fabriqué par installateur.ps1, qui fournit Build, Source et Sortie.

#define Exe "LemaireTV.exe"

[Setup]
; Ne jamais changer : c'est ce qui reconnaît une installation existante.
AppId={{6E0B7C52-3C0C-4E1B-9B57-5F1B0C9A7D41}
AppName=Lemaire TV
AppVersion={#Build}
AppPublisher=Lemaire
UninstallDisplayName=Lemaire TV
UninstallDisplayIcon={app}\{#Exe}
DefaultDirName={localappdata}\Programs\LemaireTV
UsePreviousAppDir=no
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
DisableWelcomePage=yes
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableFinishedPage=yes
CloseApplications=no
WizardStyle=modern
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
OutputDir={#Sortie}
OutputBaseFilename=LemaireTV-Installer

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userdesktop}\Lemaire TV"; Filename: "{app}\{#Exe}"; WorkingDir: "{app}"
Name: "{userprograms}\Lemaire TV"; Filename: "{app}\{#Exe}"; WorkingDir: "{app}"

[Run]
Filename: "{app}\{#Exe}"; WorkingDir: "{app}"; Flags: nowait

[UninstallDelete]
; Fichiers ajoutés ou laissés par les mises à jour faites depuis l'app.
Type: filesandordirs; Name: "{app}\data"
Type: files; Name: "{app}\*.dll"
Type: files; Name: "{app}\*.old*"
Type: files; Name: "{app}\*.nouveau"
Type: dirifempty; Name: "{app}"

[Code]
const
  CN_COMMAND = $BC00 + $0111;

{ Sans autre page avant elle, « Prêt à installer » s'affiche malgré
  DisableReadyPage : le clic sur « Installer » est fait à la place de
  l'utilisateur. }
procedure CurPageChanged(CurPageID: Integer);
begin
  if CurPageID = wpReady then
    PostMessage(WizardForm.NextButton.Handle, CN_COMMAND, 0, 0);
end;

procedure FermerApp;
var
  Code: Integer;
begin
  { Sans fenêtre : silencieux si l'app n'est pas ouverte. }
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM {#Exe}', '', SW_HIDE, ewWaitUntilTerminated, Code);
  if Code = 0 then
    Sleep(1000);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  FermerApp;
  Result := '';
end;

function InitializeUninstall: Boolean;
begin
  FermerApp;
  Result := True;
end;

{ Une ancienne copie dézippée a pu laisser une icône qui ouvrirait encore
  l'ancienne version : celle du bureau est remplacée par la nouvelle, celle de
  la barre des tâches est redirigée. L'ancien dossier n'est pas touché. }
procedure ReprendreRaccourcis(Dossier: String; Rediriger: Boolean);
var
  Rec: TFindRec;
  Shell, Lien: Variant;
  Cible: String;
begin
  Cible := ExpandConstant('{app}\{#Exe}');
  if not FindFirst(Dossier + '\*.lnk', Rec) then
    Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    repeat
      try
        Lien := Shell.CreateShortcut(Dossier + '\' + Rec.Name);
        if (CompareText(ExtractFileName(Lien.TargetPath), '{#Exe}') = 0) and
           (CompareText(Lien.TargetPath, Cible) <> 0) then
        begin
          if Rediriger then
          begin
            Lien.TargetPath := Cible;
            Lien.WorkingDirectory := ExpandConstant('{app}');
            Lien.IconLocation := Cible + ',0';
            Lien.Save;
          end
          else
            DeleteFile(Dossier + '\' + Rec.Name);
        end;
      except
        Log('Raccourci ignoré : ' + Rec.Name);
      end;
    until not FindNext(Rec);
  finally
    FindClose(Rec);
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep <> ssPostInstall then
    Exit;
  try
    ReprendreRaccourcis(ExpandConstant('{userdesktop}'), False);
    ReprendreRaccourcis(ExpandConstant('{userappdata}\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'), True);
  except
    { Un raccourci récalcitrant ne doit pas faire échouer l'installation. }
    Log('Anciens raccourcis non repris');
  end;
end;
