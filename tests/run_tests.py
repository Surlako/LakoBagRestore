from pathlib import Path
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute('ns = {}; ns.Band = function(a,b) local r,p=0,1; while a>0 and b>0 do if a%2==1 and b%2==1 then r=r+p end; a=math.floor(a/2); b=math.floor(b/2); p=p*2 end; return r end')
lua.execute((ROOT / 'LakoBagRestore/Core.lua').read_text(), 'LakoBagRestore', lua.globals().ns)
checks = lua.execute((ROOT / 'tests/core_spec.lua').read_text())
print(f'Core: {checks} assertions passed (including 300 randomized round trips).')
lua.execute((ROOT / 'LakoBagRestore/Layouts.lua').read_text(), 'LakoBagRestore', lua.globals().ns)
checks = lua.execute((ROOT / 'tests/layouts_spec.lua').read_text())
print(f'Layouts: {checks} assertions passed (migration, isolation, naming, switching, deletion, recovery).')
lua.globals().controllerCode = (ROOT / 'LakoBagRestore/LakoBagRestore.lua').read_text()
lua.globals().styleCode = (ROOT / 'LakoBagRestore/Style.lua').read_text()
lua.globals().bankButtonCode = (ROOT / 'LakoBagRestore/BankButton.lua').read_text()
lua.execute('function loadController() assert(loadstring(styleCode))("LakoBagRestore", ns); assert(loadstring(bankButtonCode))("LakoBagRestore", ns); assert(loadstring(controllerCode))("LakoBagRestore", ns) end')
checks = lua.execute((ROOT / 'tests/runtime_spec.lua').read_text())
print(f'Runtime: {checks} assertions passed (cursor, locks, interruption, bank, combat, UI).')
for path in (ROOT / 'LakoBagRestore').glob('*.lua'):
    loader = lua.eval('loadstring')
    result = loader(path.read_text(), '@' + str(path))
    assert not isinstance(result, tuple), result
    print(f'Lua 5.1 syntax OK: {path.name}')
