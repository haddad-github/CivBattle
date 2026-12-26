"""Build dist/CivBattle (v N): copy src/ and write the .modinfo with file hashes."""
import hashlib, pathlib, shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
VERSION = 1
MOD_ID = "c1b4771e-5c2d-4e0a-9f63-7a1d0be5c001"  # must match CivBattleLoadScreen.lua
BNW = "6DA07636-4123-4018-B643-6575B4EC336B"
# import=1 puts a file where include() can find it.
IMPORTED = {"CivBattleConfig.lua", "CivBattleLogic.lua", "CivBattle_Cross.lua"}

def build():
    out = ROOT / "dist" / f"CivBattle (v {VERSION})"
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    rows = []
    for f in sorted((ROOT / "src").iterdir()):
        shutil.copy2(f, out / f.name)
        md5 = hashlib.md5(f.read_bytes()).hexdigest().upper()
        rows.append(f'    <File md5="{md5}" import="{int(f.name in IMPORTED)}">{f.name}</File>')
    (out / f"CivBattle (v {VERSION}).modinfo").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<Mod id="{MOD_ID}" version="{VERSION}">
  <Properties>
    <Name>CivBattle</Name>
    <Stability>Alpha</Stability>
    <Teaser>Tug of war: buy armies, watch them march, take the enemy city.</Teaser>
    <Description>Buy armies that march and fight by themselves down a cross-shaped map.</Description>
    <Authors>CivBattle</Authors>
    <HideSetupGame>1</HideSetupGame>
    <AffectsSavedGames>1</AffectsSavedGames>
    <MinCompatibleSaveVersion>0</MinCompatibleSaveVersion>
    <SupportsSinglePlayer>1</SupportsSinglePlayer>
    <SupportsMultiplayer>0</SupportsMultiplayer>
    <SupportsHotSeat>0</SupportsHotSeat>
  </Properties>
  <Dependencies>
    <Dlc id="{BNW}" minversion="0" maxversion="999" />
  </Dependencies>
  <References />
  <Blocks />
  <Files>
{chr(10).join(rows)}
  </Files>
  <Actions>
    <OnModActivated>
      <UpdateDatabase>CivBattleData.xml</UpdateDatabase>
      <UpdateDatabase>CivBattleNations.xml</UpdateDatabase>
    </OnModActivated>
  </Actions>
  <EntryPoints>
    <EntryPoint type="Custom" file="CivBattleLoadScreen.xml">
      <Name>CivBattle</Name>
      <Description>1v1, 2v2 or free for all against bots on the cross map.</Description>
    </EntryPoint>
    <EntryPoint type="InGameUIAddin" file="CivBattle.xml">
      <Name>CivBattle</Name>
      <Description>Match rules and buy panel</Description>
    </EntryPoint>
  </EntryPoints>
</Mod>
""", encoding="utf-8")
    return out

if __name__ == "__main__":
    print(build())
