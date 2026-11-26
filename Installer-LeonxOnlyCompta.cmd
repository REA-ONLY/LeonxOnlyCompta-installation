@echo off
rem Installateur en ligne de LeonxOnlyCompta (26/11/2026) : un seul fichier, le meme pour tout le monde.
rem Double-clic : demande la cle de mise a jour, telecharge la derniere version publiee sur GitHub, la controle,
rem l'installe (sans droit administrateur) et lance Leon. La partie PowerShell est plus bas dans ce fichier.
title Installation de LeonxOnlyCompta
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -Command "$f = '%~f0'; $c = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8); $i = $c.IndexOf('#' + 'DEBUT-POWERSHELL'); & ([ScriptBlock]::Create($c.Substring($i)))"
echo.
pause
exit /b

#DEBUT-POWERSHELL
# ---------------------------------------------------------------------------------------------------------------------
# Partie PowerShell (Windows PowerShell 5.1), lue par la ligne « powershell » ci-dessus. Rien n'est écrit en clair :
# la clé reste en mémoire, puis est gardée chiffrée pour l'utilisateur Windows (DPAPI) par le module de mise à jour.
# $env:LEON_ESSAI = 1 : essai sans rien installer (version dev, profil d'essai) - pour REA / Claude seulement.
# ---------------------------------------------------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
$Depot = 'REA-ONLY/ProjetLeon'
$VersionMinimale = [version]'2026.11.26.2'   # avant : téléchargement des mises à jour défectueux
$DossierApp = 'Leon OnlyCompta - DEV'; $DossierRelais = 'Leon OnlyCompta - Relais EDI Flex'
$Essai = [bool]$env:LEON_ESSAI
$Temp = Join-Path $env:TEMP "leonx-installation-$PID"

function Dire([string]$Texte, [string]$Couleur = 'Gray') { Write-Host $Texte -ForegroundColor $Couleur }
function Stopper([string]$Raison) {
  Dire "`nInstallation arrêtée : $Raison" 'Red'
  if (Test-Path $Temp) { Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue }
  exit 1
}

Add-Type -AssemblyName PresentationFramework, System.Net.Http, System.IO.Compression, System.IO.Compression.FileSystem
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$http = New-Object System.Net.Http.HttpClient; $http.Timeout = [TimeSpan]::FromSeconds(180)
function Appeler([string]$Url, [string]$Cle, [switch]$Octets) {
  $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Get, $Url)
  $req.Headers.Add('User-Agent', 'LeonxOnlyCompta'); $req.Headers.Add('Accept', 'application/vnd.github+json'); $req.Headers.Add('X-GitHub-Api-Version', '2022-11-28')
  $req.Headers.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer', $Cle)
  try {
    $rep = $http.SendAsync($req).GetAwaiter().GetResult()
    $r = @{ Statut = [int]$rep.StatusCode; Texte = ''; Octets = $null }
    if ($Octets -and $rep.IsSuccessStatusCode) { $r.Octets = $rep.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult() } else { $r.Texte = $rep.Content.ReadAsStringAsync().GetAwaiter().GetResult() }
    $rep.Dispose(); $r
  } catch { @{ Statut = 0; Texte = $_.Exception.GetBaseException().Message } } finally { $req.Dispose() }
}

Dire 'Installation de LéonxOnlyCompta' 'Cyan'
Dire 'La fenêtre « Clé de mise à jour » s''ouvre : colle la clé donnée par REA.'

# ---------------------------------------------------------------- 1. La clé (vérifiée auprès de GitHub)
$f = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="LéonxOnlyCompta : installation" SizeToContent="WidthAndHeight" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" Topmost="True"
        FontFamily="Verdana, Segoe UI" FontSize="12.5" Background="#FFF7EC" Foreground="#2B1510">
  <Border BorderBrush="#3A0A06" BorderThickness="2" Padding="18,14" Width="420">
    <StackPanel>
      <TextBlock Text="Clé de mise à jour" FontWeight="Bold" FontSize="15"/>
      <TextBlock Margin="0,6,0,10" TextWrapping="Wrap" Foreground="#7A645C"
                 Text="Donnée par REA. Elle me permet de télécharger Léon puis ses nouvelles versions ; je la garde chiffrée sur ce PC."/>
      <PasswordBox x:Name="Cle" MinHeight="26" Padding="4,2"/>
      <TextBlock x:Name="Message" Margin="0,8,0,0" TextWrapping="Wrap" Foreground="Firebrick"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
        <Button x:Name="Annuler" Content="Annuler" Padding="12,5" Margin="0,0,8,0" Background="White" BorderBrush="#3A0A06"/>
        <Button x:Name="Ok" Content="Installer" Padding="12,5" Background="#E8341C" Foreground="White" BorderBrush="#3A0A06" FontWeight="Bold" IsDefault="True"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@)
$zoneCle = $f.FindName('Cle'); $zoneMessage = $f.FindName('Message')
$script:CleValide = ''
$f.FindName('Ok').add_Click({
  $saisie = "$($zoneCle.Password)".Trim(); $zoneCle.Clear()
  if (-not $saisie) { $zoneMessage.Text = 'Colle ou tape la clé.'; return }
  $zoneMessage.Foreground = [Windows.Media.Brushes]::DimGray; $zoneMessage.Text = 'Je vérifie auprès de GitHub…'
  $f.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Background)
  $r = Appeler "https://api.github.com/repos/$Depot" $saisie
  $zoneMessage.Foreground = [Windows.Media.Brushes]::Firebrick
  switch ($r.Statut) {
    200 { $script:CleValide = $saisie; $f.Close() }
    0 { $zoneMessage.Text = "GitHub ne répond pas (Internet ?) : $($r.Texte)" }
    401 { $zoneMessage.Text = 'Clé refusée par GitHub (fausse, expirée ou retirée).' }
    default { $zoneMessage.Text = "Cette clé ne donne pas accès au dépôt de Léon (réponse $($r.Statut))." }
  }
})
$f.FindName('Annuler').add_Click({ $f.Close() })
$f.add_ContentRendered({ $zoneCle.Focus() | Out-Null })
[void]$f.ShowDialog()
$cle = $script:CleValide; $script:CleValide = ''
if (-not $cle) { Stopper 'pas de clé' }
Dire '1. Clé acceptée par GitHub' 'Green'

# ---------------------------------------------------------------- 2. Dernière version publiée
if ($Essai) {
  $r = Appeler "https://api.github.com/repos/$Depot/commits/dev" $cle
  if ($r.Statut -ne 200) { Stopper "branche dev illisible (réponse $($r.Statut))" }
  $sha = "$(($r.Texte | ConvertFrom-Json).sha)"; $version = "dev-$($sha.Substring(0, 12))"; $ref = $sha
} else {
  $r = Appeler "https://api.github.com/repos/$Depot/git/matching-refs/tags/v" $cle
  if ($r.Statut -ne 200) { Stopper "liste des versions illisible (réponse $($r.Statut))" }
  $versions = @(($r.Texte | ConvertFrom-Json) | ForEach-Object { "$($_.ref)" -replace '^refs/tags/', '' } | ForEach-Object {
    if ($_ -match '^v(\d{4})\.(\d{1,2})\.(\d{1,2})(?:\.(\d+))?$') { [pscustomobject]@{ Etiquette = $_; V = [version]"$($Matches[1]).$([int]$Matches[2]).$([int]$Matches[3]).$(if ($Matches[4]) { [int]$Matches[4] } else { 0 })" } }
  } | Sort-Object V)
  if (-not $versions.Count) { Stopper 'aucune version publiée' }
  $derniere = $versions[-1]
  if ($derniere.V -lt $VersionMinimale) { Stopper "la dernière version publiée ($($derniere.Etiquette)) est trop ancienne pour cet installateur : REA doit publier d'abord" }
  $version = $derniere.Etiquette; $ref = $version
}
Dire "2. Version à installer : $version" 'Green'

# ---------------------------------------------------------------- 3. Téléchargement, décompression, contrôle
New-Item -ItemType Directory -Force -Path $Temp | Out-Null
$Temp = (Get-Item -LiteralPath $Temp).FullName   # chemin long (TEMP peut être en nom court 8.3)
$p = Appeler "https://api.github.com/repos/$Depot/zipball/$ref" $cle -Octets
if ($p.Statut -ne 200 -or -not $p.Octets) { Stopper "téléchargement impossible (réponse $($p.Statut))" }
$zip = Join-Path $Temp 'leon.zip'; [IO.File]::WriteAllBytes($zip, $p.Octets)
$kit = Join-Path $Temp 'LeonxOnlyCompta'
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
  foreach ($e in $archive.Entries) {
    if (-not $e.Name) { continue }
    $parties = ($e.FullName -replace '\\', '/').Split('/')
    if ($parties.Count -lt 3) { continue }
    $base = if ($parties[1] -eq $DossierApp) { $kit } elseif ($parties[1] -eq $DossierRelais) { Join-Path $kit 'relais' } else { continue }
    $relatif = $parties[2..($parties.Count - 1)] -join '\'
    if ($relatif -match '(^|\\)\.\.(\\|$)') { continue }
    $cible = Join-Path $base $relatif
    New-Item -ItemType Directory -Force -Path (Split-Path $cible) | Out-Null
    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $cible, $true)
  }
} finally { $archive.Dispose() }
if (-not (Test-Path -LiteralPath (Join-Path $kit 'Leon-MiseAJour.ps1'))) { Stopper 'version sans module de mise à jour' }
. (Join-Path $kit 'Leon-MiseAJour.ps1')   # même contrôle que les postes, même coffre pour la clé
$erreur = Test-LeonPaquet $kit (Join-Path $kit 'relais') $(if ($Essai) { 'dev' } else { 'prod' })
if ($erreur) { Stopper "version refusée au contrôle : $erreur" }
[IO.File]::WriteAllText((Join-Path $kit 'version.txt'), $version)
Dire '3. Téléchargée et contrôlée' 'Green'

# ---------------------------------------------------------------- 4. Installation
if ($Essai) {
  Dire "`nESSAI : tout est prêt dans $kit ($(@(Get-ChildItem $kit -Recurse -File).Count) fichiers) ; rien n'est installé." 'Yellow'
  Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
  exit 0
}
Set-LeonJetonGithub $cle   # chiffrée pour cet utilisateur Windows : l'installeur ne la redemande pas
$cle = $null
Dire '4. Installation…' 'Cyan'
& "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $kit 'Installer-BoiteAOutils.ps1')
$code = $LASTEXITCODE
Remove-Item $Temp -Recurse -Force -ErrorAction SilentlyContinue
if ($code -and $code -ne 0) { Stopper "l'installeur a signalé une erreur (code $code)" }
Dire "`nLéonxOnlyCompta $version est installé. Au premier lancement, connecte-toi avec ton compte Microsoft du cabinet ;" 'Green'
Dire 'Léon installera ensuite son relais dans ta session Flex (ne touche pas au clavier pendant qu''il tape).' 'Green'
