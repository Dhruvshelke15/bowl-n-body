# Compares data/foods.json with the USDA SR Legacy database. Prints DIFF where a value is over 12 percent off
# Get the zip called sr_legacy_food_csv from https://fdc.nal.usda.gov/download-datasets and unzip it, then run
# python3 tools/check_foods.py UNZIPPED_FOLDER data/foods.json
import csv,json,sys,re
d=sys.argv[1]; foods=json.load(open(sys.argv[2])); foods=foods.get('foods',foods) if isinstance(foods,dict) else foods
N={'1008':'cal','1003':'protein_g','1005':'carbs_g','1079':'fiber_g','1004':'fat_g'}
desc={r['fdc_id']:r['description'] for r in csv.DictReader(open(d+'/food.csv'))}
val={}
for r in csv.DictReader(open(d+'/food_nutrient.csv')):
    if r['nutrient_id'] in N: val.setdefault(r['fdc_id'],{})[N[r['nutrient_id']]]=float(r['amount'])
Q=dict(l.split('=',1) for l in '''chicken_breast_raw=Chicken, broiler or fryers, breast, skinless, boneless, meat only, raw
chicken_boiled_meat=Chicken, broilers or fryers, leg, meat only, cooked, stewed
tuna_light_drained=Fish, tuna, light, canned in water, drained solids
egg=Egg, whole, raw, fresh
greek_yogurt_nonfat=Yogurt, Greek, plain, nonfat
tofu_firm=Tofu, firm, prepared with calcium sulfate and magnesium chloride
tofu_extra_firm=Tofu, extra firm, prepared with nigari
soy_chunks_dry=Soy flour, defatted
whey=Beverages, Protein powder whey based
black_beans_dry=Beans, black, mature seeds, raw
kidney_beans_dry=Beans, kidney, red, mature seeds, raw
masoor_dry=Lentils, raw
chickpeas_dry=Chickpeas (garbanzo beans, bengal gram), mature seeds, raw
black_beans_canned=Beans, black, mature seeds, canned, low sodium
oats_dry=Cereals, oats, regular and quick, not fortified, dry
rice_dry=Rice, white, long-grain, regular, raw, enriched
bread_multigrain=Bread, multi-grain
roti_whole_wheat=Bread, chapati or roti, whole wheat, commercially prepared, frozen
pasta_dry=Pasta, dry, enriched
panko=Bread, crumbs, dry, grated, plain
milk_skim=Milk, nonfat, fluid, with added vitamin A
soy_milk=Soymilk, original and vanilla, unfortified
cream_heavy=Cream, fluid, heavy whipping
apple=Apples, raw, with skin
banana=Bananas, raw
berries_frozen=Blueberries, frozen, unsweetened
pear=Pears, raw
raisins=Raisins, dark, seedless
onion=Onions, raw
garlic=Garlic, raw
tomato=Tomatoes, red, ripe, raw, year round average
bell_pepper=Peppers, sweet, red, raw
spinach=Spinach, raw
broccoli=Broccoli, raw
mixed_veg_frozen=Vegetables, mixed, frozen, unprepared
carrot=Carrots, raw
cucumber=Cucumber, with peel, raw
coriander_fresh=Coriander (cilantro) leaves, raw
lemon_juice=Lemon juice, raw
flax_ground=Seeds, flaxseed
chia=Seeds, chia seeds, dried
almonds=Nuts, almonds
peanut_butter=Peanut butter, smooth style, without salt
coconut_grated=Nuts, coconut meat, raw
oil=Oil, canola
soy_sauce=Soy sauce made from soy and wheat (shoyu)
honey=Honey
cornstarch=Cornstarch
whole_wheat_flour=Wheat flour, whole-grain
besan=Chickpea flour (besan)
moong_dal_dry=Mung beans, mature seeds, raw
toor_dal_dry=Pigeon peas (red gram), mature seeds, raw
semolina=Semolina, enriched
poha_dry=Rice, white, medium-grain, raw, enriched
cabbage=Cabbage, raw
zucchini=Squash, summer, zucchini, includes skin, raw
green_beans=Beans, snap, green, raw
peas_frozen=Peas, green, frozen, unprepared
peanuts=Peanuts, all types, raw
cocoa_powder=Cocoa, dry powder, unsweetened'''.split('\n'))
K=list(N.values())
for f in foods:
    q=Q.pop(f['id'],None)
    m=[i for i,x in desc.items() if q and x.lower().startswith(q.lower())]
    a=f['per_100g']
    atw=4*(a['protein_g']+a['carbs_g'])+9*a['fat_g']
    if not m: print('NOMATCH',f['id'],q,[a[k] for k in K],'atwater',round(atw)); continue
    m.sort(key=lambda i:(len(desc[i]),i)); u=val[m[0]]
    u={k:u.get(k,0) for k in K}
    off=[k for k in K if abs(a[k]-u[k])>max(0.12*u[k],{'cal':8}.get(k,1.0))]
    print('ok  ' if not off else 'DIFF',f['id'],'|',desc[m[0]][:70],m[0],'|' ,'' if not off else ' '.join(f'{k}:{a[k]}/{u[k]}' for k in K))
print('unused',list(Q))
