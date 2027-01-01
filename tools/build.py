"""Stage an isolated Windows build. No editor or compiler intermediates enter the project."""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCATIONS = ('Northbank', 'Tideway', 'Mesa', 'Meridian', 'Violet', 'Estuary', 'Overpass', 'Glasshouse', 'Hearth')
SITE = ('Northbank-canopy.png', 'Northbank-ground.site') + tuple(
    name + suffix for name in LOCATIONS for suffix in ('.site', '-light.site'))
GAME_TYPES = {'.gd','.gdshader','.gdextension','.godot','.tscn','.tres','.res','.ttf',
              '.jpg','.hdr','.png','.svg','.glb','.webp','.ogg','.wav','.json','.csv'}
PACKED_LIGHT_SIDES = {'Estuary-light.site': 2048, 'Overpass-light.site': 512,
                      'Glasshouse-light.site': 512, 'Hearth-light.site': 512}

def checksum(path):
    h=hashlib.sha256()
    with path.open('rb') as file:
        for chunk in iter(lambda:file.read(1<<20),b''):
            h.update(chunk)
    return h.hexdigest()

def inventory(folder):
    return {p.relative_to(folder).as_posix():checksum(p)
            for p in sorted(folder.rglob('*')) if p.is_file()}

def native_id(work,project,firmware):
    files={'sources':inventory(ROOT/'src'),'bindings':checksum(ROOT/'tools/bindings.json'),
           'builder':checksum(ROOT/'tools/build.py'),
           'module':checksum(project/'bin/kiln.dll')}
    if firmware:
        files['controller']={name:checksum(work/'firmware/b'/name)
                             for name in ('bf_flight.dll','bf_flight.lib')}
        files['api']=checksum(ROOT/'firmware/bf_flight.h')
        if checksum(project/'bin/bf_flight.dll')!=files['controller']['bf_flight.dll']:
            raise ValueError('Mismatched virtual controller. Rebuild without --no-compile.')
    return files

def export_project(work,project,build_id,firmware):
    # Development imports are incremental. Build each export in a clean tree
    # so removed assets, test scripts and local files cannot survive a sync.
    clean=work/'out'/build_id
    clean.mkdir(parents=True,exist_ok=False)
    source=ROOT/'game'
    for p in source.rglob('*'):
        name=p.relative_to(source)
        if p.is_symlink() or not p.resolve().is_relative_to(source.resolve()):
            raise ValueError(f'Link in project source: {name}')
        if not p.is_file() or any(s.startswith('.') for s in name.parts):
            continue
        if p.suffix.lower() not in GAME_TYPES:
            raise ValueError(f'Unexpected file in game source: {name}')
        dst=clean/name
        dst.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(p,dst)
    for name in (*SITE,'BuildInfo.gd','export_presets.cfg','bin/kiln.dll'):
        dst=clean/name
        dst.parent.mkdir(parents=True,exist_ok=True)
        if name in PACKED_LIGHT_SIDES:
            from lightpack import pack
            pack(project/name,dst,PACKED_LIGHT_SIDES[name])
        else:
            shutil.copy2(project/name,dst)
    if firmware:
        shutil.copy2(project/'bin/bf_flight.dll',clean/'bin')
    return clean

def prepare(work):
    if not work.is_absolute() or ROOT in work.parents or work.name != 'work':
        raise ValueError("Pass the absolute local thread work directory.")
    work.mkdir(exist_ok=True,parents=True)
    os.chdir(work)
    for key, folder in [('TEMP',''),('TMP',''),('APPDATA','test/roaming'),('LOCALAPPDATA','test/local'),
                       ('PYTHONPYCACHEPREFIX','pycache'),('PIP_CACHE_DIR','pip')]:
        target = work / folder
        target.mkdir(exist_ok=True,parents=True)
        os.environ[key] = str(target)
    os.environ['PYTHONPATH']=str(work/'pylibs')
    os.environ["GODOT_SILENCE_ROOT_WARNING"]="1"

def run(cmd,log,cwd=None,timeout=300):
    with open(log,'w',encoding='utf8') as dst:
        res = subprocess.run(cmd,stdout=dst,stderr=subprocess.STDOUT,cwd=cwd,timeout=timeout)
    out = Path(log).read_text('utf8',errors='replace')
    errors = [s for s in out.splitlines() if ('ERROR:' in s or 'SCRIPT ERROR' in s or 'error C' in s or 'fatal error' in s)]
    if res.returncode or errors:
        print('\n'.join(out.splitlines()[-34:]),flush=True)
        raise SystemExit(f'{Path(log).name} failed ({res.returncode}): {errors[:4]}')
    return out

def msvc():
    vswhere = Path(os.environ['ProgramFiles(x86)']) / 'Microsoft Visual Studio/Installer/vswhere.exe'
    path = subprocess.check_output([vswhere,'-latest','-products','*','-requires','Microsoft.VisualStudio.Component.VC.Tools.x86.x64','-property','installationPath'],text=True).strip()
    return Path(path)/'VC/Auxiliary/Build/vcvars64.bat'

def compile_native(work,project,firmware):
    cpp = work/'cpp'
    target = work/'obj'
    target.mkdir(exist_ok=True)
    (project/'bin').mkdir(exist_ok=True)
    lib=cpp/'bin/libgodot-cpp.windows.template_release.x86_64.lib'
    if not lib.exists():
        run([sys.executable,'-B','-m','SCons','platform=windows','target=template_release','arch=x86_64',
             'api_version=4.8','use_static_cpp=yes','disable_exceptions=no','build_profile='+str(ROOT/'tools/bindings.json'),'-j8'],
             work/'cpp.log',cpp,timeout=600)
    # cl keeps __FILE__ in the binding diagnostics. Relative includes keep the
    # developer's local profile and build directory out of those messages.
    include=Path(os.path.relpath(cpp, target))
    flags = ['/nologo','/EHsc','/std:c++17','/Zc:__cplusplus','/utf-8','/MT','/O2','/permissive-','/bigobj','/W3','/external:anglebrackets','/external:W0',
             '/DTYPED_METHOD_BIND','/DNOMINMAX','/DWINDOWS_ENABLED','/DTHREADS_ENABLED','/DNDEBUG','/DGDEXTENSION',
             '/I'+str(include/'include'),'/I'+str(include/'gen/include'),'/I'+str(ROOT/'src'),'/I'+str(ROOT/'firmware')]
    inputs = [str(ROOT/'src/Kiln.cpp'),str(lib)]
    if firmware:
        # No static firmware import. The host owns one verified local image.
        module=work/'firmware/b/bf_flight.dll'
        pin=checksum(module)
        flags += ['/DKILN_BF','/DKILN_BF_SHA256='+pin]
        shutil.copy2(module,project/'bin')
        if checksum(project/'bin/bf_flight.dll')!=pin:
            raise ValueError('Controller changed during build')
    # ASCII response files are built in the object directory. cl runs under VS's own environment.
    args=flags+['/LD']+inputs+['/link','/INCREMENTAL:NO','/OPT:REF','/OPT:ICF','/OUT:'+str(project/'bin/kiln.dll')]
    (target/'build.rsp').write_text(subprocess.list2cmdline(args)+'\n',encoding='utf8')
    (target/'build.cmd').write_text(f'@call "{msvc()}" >nul || exit /b 1\n@cl @build.rsp\n',encoding='utf8')
    out=run(['cmd.exe','/D','/C','build.cmd'],work/'native.log',target)
    print(out[-700:],flush=True)
    data=(project/'bin/kiln.dll').read_bytes().lower()
    for folder in (work, ROOT):
        for address in (str(folder), folder.as_posix()):
            for encoding in ('utf8','utf-16-le'):
                if address.encode(encoding).lower() in data:
                    raise ValueError('Local build path embedded in the native library.')

def bake_light(work):
    source=ROOT/'tools/site/Skylight.cpp'
    tool=work/'sky.exe'
    if not tool.is_file() or tool.stat().st_mtime_ns<source.stat().st_mtime_ns:
        command = f'@call "{msvc()}" >nul || exit /b 1\n@cl /nologo /EHsc /O2 /std:c++17 /MT /W4 /utf-8 "{source}" /Fe:sky.exe\n'
        (work/'sky.cmd').write_text(command,encoding='utf8')
        run(['cmd.exe','/D','/C','sky.cmd'],work/'sky-build.log',work)
    for name in LOCATIONS:
        span=['4096'] if name=='Estuary' else []
        print(run([tool,name+'.site',name+'-light.site',*span],work/(name+'-sky.log'),work).strip())

def sync(src,dst):
    for file in src.rglob('*'):
        if file.is_file():
            target=dst/file.relative_to(src)
            target.parent.mkdir(exist_ok=True,parents=True)
            if not target.exists() or file.stat().st_mtime_ns!=target.stat().st_mtime_ns or file.stat().st_size!=target.stat().st_size:
                shutil.copy2(file,target)

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('work',type=Path)
    ap.add_argument('--export',metavar="ID")
    ap.add_argument('--firmware',action='store_true')
    ap.add_argument('--no-compile',action='store_true')
    ap.add_argument('--no-import',action='store_true')
    ap.add_argument('--world',action='store_true')
    options=ap.parse_args()
    if options.export is not None and not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_.-]*',options.export):
        ap.error("Use a simple, new build name.")
    work=options.work.resolve()
    prepare(work)
    if options.export and any((work/d/options.export).exists() for d in ('stage','out')):
        raise FileExistsError('Choose a new candidate ID. Previous builds are retained.')
    engine=work/'engine'
    exe=engine/'Godot_v4.8-stable_win64_console.exe'
    project=work/('sim-bf' if options.firmware else 'sim')
    project.mkdir(exist_ok=True)
    sync(ROOT/'game',project)
    companion=work/'bf-app/Betaflight-App.zip'
    digest=hashlib.sha256(companion.read_bytes()).hexdigest() if options.firmware and companion.is_file() else ''
    (project/'BuildInfo.gd').write_text('extends RefCounted\nconst COMPANION="'+digest+'"\n',encoding='utf8')
    receipt=work/('native-bf.json' if options.firmware else 'native.json')
    if not options.no_compile:
        compile_native(work,project,options.firmware)
        receipt.write_text(json.dumps(native_id(work,project,options.firmware),indent=2),encoding='utf8')
    elif options.export and (not receipt.is_file() or json.loads(receipt.read_text(encoding='utf8'))!=native_id(work,project,options.firmware)):
        raise ValueError('Native source or module changed. Rebuild without --no-compile.')
    if options.world or options.export:
        run([sys.executable,'-B',ROOT/'tools/site/generate.py',work/'Northbank.site'],work/'site.log')
        print((work/'site.log').read_text()[-600:])
        print(run([sys.executable,'-B',ROOT/'tools/site/locations.py',work],work/'locations.log').strip())
        bake_light(work)
    for asset in SITE:
        if (work/asset).is_file():
            shutil.copy2(work/asset,project)
    cfg=(ROOT/'tools/export.cfg').read_text().replace('@TEMPLATES@',(engine/'templates').as_posix())
    (project/'export_presets.cfg').write_text(cfg,encoding='utf8')
    if not options.no_import:
        run([exe,'--headless','--path',project,'--import'],work/'import.log',timeout=480)
    print("Ready",project,flush=True)
    if options.export:
        project=export_project(work,project,options.export,options.firmware)
        source=inventory(project)
        run([exe,'--headless','--path',project,'--import'],work/'clean-import.log',timeout=480)
        stage=work/'stage'/options.export
        stage.mkdir(exist_ok=False,parents=True)
        run([exe,'--headless','--path',project,'--export-release','Windows Desktop',stage/'Kiln.exe'],work/'export.log')
        if options.firmware:
            shutil.copy2(project/'bin/bf_flight.dll',stage)
            if digest:
                shutil.copy2(companion,stage)
                if hashlib.sha256((stage/companion.name).read_bytes()).hexdigest()!=digest:
                    raise RuntimeError("Companion changed during export")
        if (ROOT/'licenses').is_dir(): sync(ROOT/'licenses',stage/'Licenses')
        if options.firmware: sync(ROOT/'firmware/licenses',stage/'Licenses/Firmware')
        evidence={'build':options.export,'inputs':source,'outputs':inventory(stage)}
        (work/'out'/(options.export+'.json')).write_text(json.dumps(evidence,indent=2),encoding='utf8')
        print('Exported',stage,[(p.name,p.stat().st_size) for p in stage.iterdir()])

if __name__=='__main__':main()
