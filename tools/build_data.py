# builds foods.json recipes.json and test_vectors.json
# all macros are computed here so no number is typed twice
import json, os
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")

# id, name, category, cal, protein, carbs, fiber, fat per 100 g, tags, pack grams, pack price usd, price source
F = """
chicken_breast_raw|Chicken breast, raw|protein|120|22.5|0|0|2.6|meat|454|3.57|estimate
chicken_breast_frozen|Frozen chicken breast with added broth, raw|protein|110|20.5|0|0|2.7|meat|3629|19.94|walmart_listing
chicken_leg_bone_in|Chicken leg quarter, no skin, bone in, raw as weighed|protein|90|14|0|0|3.7|meat|2268|5.94|user_seen
chicken_boiled_meat|Boiled leg meat, no skin or bone|protein|185|26.3|0|0|8.1|meat|0|0|none
tuna_light_drained|Canned light tuna, drained|protein|86|19.4|0|0|1|fish|113|1.00|estimate
egg|Egg, whole|protein|143|12.6|0.7|0|9.5|egg|1800|8.12|walmart_listing
greek_yogurt_nonfat|Greek yogurt, plain nonfat|protein|59|10.2|3.6|0|0.4|dairy|907|3.50|estimate
paneer_low_fat|Paneer, low fat|protein|180|18|4|0|10|dairy|400|5.50|estimate
tofu_firm|Tofu, firm|protein|82|8.2|2.4|0.6|4.7|soy|454|2.22|walmart_listing
tofu_extra_firm|Tofu, extra firm|protein|105|11.5|2.5|0.8|5.8|soy|397|2.92|walmart_listing
soy_chunks_dry|Soy chunks, dry|protein|345|52|33|13|0.5|soy|200|2.00|estimate
whey|Whey protein powder|protein|406|75|9.4|0|7.8|dairy|2558|49.98|sale_price
pea_protein|Pea protein powder|protein|390|78|8|3|5|none|907|25.00|estimate
black_beans_dry|Black beans, dry|legume|341|21.6|62.4|15.5|1.4|none|1814|4.00|estimate
kidney_beans_dry|Red kidney beans, dry|legume|337|22.5|61.3|15.2|1.1|none|907|3.00|estimate
masoor_dry|Masoor dal, dry|legume|352|24.6|63.4|10.7|1.1|none|454|1.50|estimate
chickpeas_dry|Chickpeas, dry|legume|378|20.5|63|12.2|6|none|907|3.00|estimate
black_beans_canned|Black beans, canned, drained and rinsed|legume|91|6|16.6|6.9|0.3|none|250|1.00|estimate
oats_dry|Oats, dry|grain|379|13.2|67.7|10.1|6.5|gluten_risk|1190|3.50|estimate
rice_dry|White rice, dry|grain|360|7|79|1.3|0.7|none|2268|3.50|estimate
bread_multigrain|Multigrain bread|grain|267|11|51|6.7|4.4|gluten,soy|680|2.88|user_seen
roti_whole_wheat|Whole wheat roti, plain, ready made|grain|264|9|55|9|1.5|gluten|400|3.50|estimate
pasta_protein_dry|Protein pasta, dry|grain|340|18|68|10|2|gluten|411|2.50|estimate
pasta_dry|Pasta, dry|grain|371|13|74.7|3.2|1.5|gluten|454|1.25|estimate
panko|Panko breadcrumbs|grain|380|12|74|4|4|gluten|227|2.00|estimate
milk_skim|Milk, skim|dairy|34|3.4|5|0|0.1|dairy|3785|3.00|estimate
soy_milk|Soy milk, unsweetened|dairy_alt|33|2.9|1.7|0.5|1.8|soy|1890|3.50|estimate
cream_heavy|Cream, heavy|fat|340|2.8|2.7|0|36|dairy|473|3.50|estimate
apple|Apple with skin|fruit|52|0.3|13.8|2.4|0.2|none|454|3.32|user_seen
banana|Banana|fruit|89|1.1|22.8|2.6|0.3|none|454|0.60|estimate
berries_frozen|Mixed berries, frozen|fruit|50|0.8|12|3|0.3|none|1361|10.74|user_seen
pear|Pear with skin|fruit|57|0.4|15.2|3.1|0.1|none|454|5.74|user_seen
raisins|Raisins|fruit|299|3.1|79.2|3.7|0.5|none|567|4.00|estimate
onion|Onion|veg|40|1.1|9.3|1.7|0.1|root,onion_garlic|1361|3.00|estimate
garlic|Garlic|veg|149|6.4|33.1|2.1|0.5|root,onion_garlic|100|1.00|estimate
ginger_garlic_paste|Ginger garlic paste|veg|100|3|20|2|1|root,onion_garlic|300|3.00|estimate
tomato|Tomato|veg|18|0.9|3.9|1.2|0.2|none|454|1.30|estimate
bell_pepper|Bell pepper|veg|26|1|6|2.1|0.3|none|160|1.00|estimate
spinach|Spinach|veg|23|2.9|3.6|2.2|0.4|none|283|2.50|estimate
broccoli|Broccoli|veg|34|2.8|6.6|2.6|0.4|none|340|1.20|estimate
mixed_veg_frozen|Mixed vegetables, frozen|veg|65|3.3|13.4|4|0.5|root|340|1.20|estimate
carrot|Carrot|veg|38|0.8|9|2.8|0.2|root|907|1.50|estimate
cucumber|Cucumber|veg|15|0.7|3.6|0.5|0.1|none|300|0.70|estimate
coriander_fresh|Fresh coriander|veg|23|2.1|3.7|2.8|0.5|none|60|0.80|estimate
lemon_juice|Lemon juice|veg|22|0.4|6.9|0.3|0.2|none|45|0.50|estimate
flax_ground|Flaxseed, ground|seed|534|18.3|28.9|27.3|42.2|none|454|3.50|estimate
chia|Chia seeds|seed|486|16.5|42.1|34.4|30.7|none|454|6.00|estimate
almonds|Almonds|fat|579|21.2|21.6|12.5|49.9|tree_nut|454|6.00|estimate
peanut_butter|Peanut butter|fat|597|22|22|5|51|peanut|1134|4.50|estimate
coconut_grated|Coconut, fresh grated|fat|354|3.3|15.2|9|33.5|coconut|200|2.50|estimate
oil|Cooking oil|fat|884|0|0|0|100|none|473|4.00|estimate
soy_sauce|Soy sauce|sauce|53|8.1|4.9|0.8|0.6|soy,gluten|443|2.00|estimate
honey|Honey|sweet|304|0.3|82.4|0.2|0|honey|340|4.00|estimate
cornstarch|Cornstarch|pantry|381|0.3|91.3|0.9|0.1|none|454|1.50|estimate
whole_wheat_flour|Whole wheat flour (atta)|grain|340|13.2|72|10.7|2.5|gluten|4536|12.00|estimate
besan|Chickpea flour (besan)|legume|387|22.4|57.8|10.8|6.7|none|907|4.00|estimate
moong_dal_dry|Split moong dal, dry|legume|347|24|63|8.2|1.2|none|907|4.00|estimate
toor_dal_dry|Toor dal, dry|legume|343|21.7|62.8|15|1.5|none|907|4.00|estimate
semolina|Semolina (rava), dry|grain|360|12.7|72.8|3.9|1.1|gluten|907|3.50|estimate
poha_dry|Flattened rice (poha), dry|grain|350|6.6|77|2|1.2|none|907|3.50|estimate
cabbage|Cabbage|veg|25|1.3|5.8|2.5|0.1|none|907|1.80|estimate
zucchini|Zucchini|veg|17|1.2|3.1|1|0.3|none|454|1.60|estimate
green_beans|Green beans|veg|31|1.8|7|2.7|0.2|none|340|1.50|estimate
peas_frozen|Green peas, frozen|veg|77|5.2|13.6|4.5|0.4|none|340|1.20|estimate
peanuts|Peanuts|fat|567|25.8|16.1|8.5|49.2|peanut|454|2.50|estimate
cocoa_powder|Cocoa powder, unsweetened|pantry|228|19.6|57.9|33|13.7|none|227|3.50|estimate
"""
# store aisle. pantry and frozen foods keep, so what is left carries into the next list
AISLE={"Produce":"apple banana pear onion garlic tomato bell_pepper spinach broccoli carrot cucumber coriander_fresh lemon_juice coconut_grated cabbage zucchini green_beans",
 "Meat":"chicken_breast_raw chicken_leg_bone_in chicken_boiled_meat",
 "Dairy, eggs and tofu":"egg greek_yogurt_nonfat paneer_low_fat tofu_firm tofu_extra_firm milk_skim soy_milk cream_heavy",
 "Bakery":"bread_multigrain roti_whole_wheat",
 "Frozen":"chicken_breast_frozen berries_frozen mixed_veg_frozen peas_frozen"}
AISLE={f:a for a,ids in AISLE.items() for f in ids.split()}
foods, fi = [], {}
for line in F.strip().splitlines():
    i,n,c,cal,p,cb,fb,ft,tags,pg,pp,src = line.split("|")
    tags = [] if tags=="none" else tags.split(",")
    d = dict(id=i,name=n,category=c,per_100g=dict(cal=float(cal),protein_g=float(p),carbs_g=float(cb),fiber_g=float(fb),fat_g=float(ft)),
             tags=tags, aisle=AISLE.get(i,"Pantry"), keeps=AISLE.get(i,"Pantry") in ("Pantry","Frozen"), price=None if src=="none" else dict(pack_g=int(pg),usd=float(pp),source=src))
    foods.append(d); fi[i]=d

BLOCK = dict(non_vegetarian=[], eggetarian=["meat","fish"], vegetarian=["meat","fish","egg"],
             vegan=["meat","fish","egg","dairy","honey"], jain=["meat","fish","egg","honey","root","onion_garlic"])
def diets(tags): return [d for d,b in BLOCK.items() if not set(b)&set(tags)]
for f in foods: f["allowed_diets"]=diets(f["tags"])

# spice tags. a spice missing here stops the build
SP={k.strip():[] for k in """amchur,baking powder,bay leaf,black pepper,cardamom,chaat masala,chicken masala,chili flakes,
chili powder,cinnamon,cloves,coriander,coriander powder,cumin,cumin powder,curry leaves,dry ginger powder,dry red chili,fenugreek seeds,
garam masala,green chili,kashmiri chili,kasuri methi,lemon,mint,mustard seeds,oregano,paprika,salt,tandoori masala,turmeric,vanilla""".split(",")}
SP["ginger"]=["root"]; SP["garlic powder"]=["root","onion_garlic"]
# hing is often mixed with wheat flour
SP["hing"]=["gluten_risk"]
# brands differ. some blends have onion, garlic or other extras so the app says to check the label
LABEL=["garam masala","chaat masala","chicken masala","tandoori masala","hing"]

assert set(AISLE)<=set(fi)

GF="Cook poultry to 165F at the thickest part. Color alone is not a safe check."
R=[]
def rec(id,name,slot,servings,mins,tools,ing,spices,steps,swaps=None,safety=None):
    t=dict(cal=0,protein_g=0,carbs_g=0,fiber_g=0,fat_g=0); tags=set()
    for k,g in ing.items():
        for m in t: t[m]+=fi[k]["per_100g"][m]*g/100
        tags|=set(fi[k]["tags"])
    spices=[x.strip() for x in spices.split(",")] if spices else []
    for x in spices: tags|=set(SP[x])
    R.append(dict(id=id,name=name,slots=slot.split(","),servings=servings,total_minutes=mins,tools=tools.split(","),
      ingredients=[dict(food_id=k,grams=g) for k,g in ing.items()],spices=spices,check_labels=[x for x in spices if x in LABEL],
      steps=steps,swaps=swaps or [],safety=safety or [],contains=sorted(tags),allowed_diets=diets(tags),
      per_serving={k:round(v/servings,0 if k=="cal" else 1) for k,v in t.items()}))
JN="For Jain, drop onion, garlic and ginger. Use hing, dry ginger powder and extra tomato."
VG="For vegan, swap Greek yogurt for unsweetened soy yogurt and recompute macros."

rec("oats_bowl","Oats yogurt bowl","breakfast",1,5,"microwave",dict(oats_dry=35,milk_skim=60,greek_yogurt_nonfat=100,flax_ground=7,apple=90),"cinnamon",
 ["Cook the oats in the milk and a splash of water for 90 seconds.","Let it cool a little so the yogurt does not split.","Stir in yogurt and flax. Top with diced apple and cinnamon."],["Berries 60 g or half a pear can replace the apple."])
rec("masala_oats","Masala oats","breakfast",1,12,"stove",dict(oats_dry=40,onion=50,tomato=60,oil=4.5),"cumin,turmeric,chili powder,salt",
 ["Cook onion and tomato in oil with the spices until soft.","Add 200 ml water and boil.","Stir in oats and cook 3 minutes until thick."],["Add 2 boiled eggs or 100 g tofu for protein.",JN])
rec("baked_oats","Apple cinnamon baked oats","breakfast,dessert",2,35,"oven",dict(oats_dry=70,apple=180,egg=100,greek_yogurt_nonfat=150,milk_skim=60,flax_ground=7),"cinnamon,baking powder,salt",
 ["Heat oven to 350F.","Whisk eggs, yogurt and milk. Stir in the dry items and apple.","Bake in a small greased dish 25 minutes until set."])
rec("masala_omelette","Masala omelette","breakfast,lunch",1,12,"stove",dict(egg=150,onion=40,tomato=40,bell_pepper=40,oil=4.5),"turmeric,chili powder,green chili,salt",
 ["Beat the eggs with chopped veg and spices.","Cook covered on medium in the oil until fully set."])
rec("egg_bhurji","Egg bhurji","breakfast,dinner",1,10,"stove",dict(egg=150,onion=55,tomato=80,oil=2.5),"turmeric,chili powder,coriander,salt",
 ["Cook onion in oil until soft.","Add tomato and spices for 2 minutes.","Pour in beaten eggs and scramble on low until set."])
rec("egg_curry","Egg curry","lunch,dinner",2,30,"stove",dict(egg=250,onion=110,tomato=240,ginger_garlic_paste=8,oil=9),"cumin,chili powder,coriander powder,turmeric,garam masala,salt",
 ["Boil and peel the eggs.","Cook onion golden in oil. Add paste, then tomato and spices until oil shows.","Add 150 ml water, simmer 5 minutes, add eggs and simmer 3 more."])
rec("egg_fried_rice","Egg fried rice","lunch,dinner",1,15,"stove",dict(egg=150,rice_dry=35,mixed_veg_frozen=100,garlic=6,soy_sauce=10,oil=4.5),"black pepper",
 ["Use cold cooked rice.","Scramble the eggs and set aside.","Cook garlic and veg on high 3 minutes. Add rice, soy and pepper for 3 minutes. Return the eggs."],safety=["Cool cooked rice fast and chill it within 1 hour. Reheat until steaming."])
rec("masala_french_toast","Masala french toast","breakfast",1,15,"stove",dict(egg=250,bread_multigrain=90,milk_skim=30,onion=30,oil=4.5),"turmeric,chili powder,coriander,salt",
 ["Beat eggs, milk, onion and spices.","Soak the bread, then cook 2 to 3 minutes a side.","Cook the leftover egg as a small omelette."],["Sweet version uses cinnamon and vanilla in place of onion and spices."])
rec("rajma","Rajma or black bean curry","lunch,dinner",2,50,"stove,pressure_cooker",dict(black_beans_dry=150,onion=110,tomato=200,ginger_garlic_paste=8,oil=6.5),"cumin,coriander powder,turmeric,chili powder,garam masala,salt",
 ["Soak the beans 8 hours, then drain and rinse.","Pressure cook until a bean squashes easily, about 4 whistles and 5 minutes on low.","Cook onion golden in oil. Add paste, then tomato and spices until oil shows.","Add beans and some cooking water. Simmer 10 minutes. Finish with garam masala."],[JN],
 ["Red kidney beans must be boiled hard for at least 10 minutes. Never slow cook them from raw."])
rec("dal_tadka","Dal tadka","lunch,dinner",2,25,"stove",dict(masoor_dry=100,garlic=9,oil=4.5),"turmeric,cumin,fenugreek seeds,chili powder,salt",
 ["Rinse the dal and boil with turmeric and salt 20 minutes until mushy.","Fry cumin, fenugreek and garlic in oil until golden.","Pour over the dal."],[JN])
rec("chana_masala","Chickpea curry","lunch,dinner",2,50,"stove,pressure_cooker",dict(chickpeas_dry=150,onion=110,tomato=200,ginger_garlic_paste=8,oil=6.5),"cumin,coriander powder,turmeric,chili powder,amchur,salt",
 ["Soak the chickpeas 8 hours, then pressure cook until soft.","Make the same onion tomato masala as rajma.","Add chickpeas and simmer 10 minutes."],[JN])
rec("bean_chaat","Black bean chaat","lunch,snack",1,5,"none",dict(black_beans_canned=250,onion=30,tomato=60,cucumber=60,lemon_juice=10),"chaat masala,green chili",
 ["Rinse the beans well.","Mix everything and serve."],["For Jain, drop the onion."])
rec("bean_soup","Black bean soup","lunch,dinner",1,20,"stove",dict(black_beans_dry=75,onion=55,garlic=9,oil=2.5,lemon_juice=5),"cumin,black pepper,salt",
 ["Use cooked beans.","Cook onion and garlic in oil. Add beans and 300 ml water with spices. Simmer 10 minutes.","Blend half and stir it back in. Finish with lemon."])
rec("bean_sundal","Black bean sundal","lunch,snack",1,10,"stove",dict(black_beans_dry=75,oil=4.5,coconut_grated=7,lemon_juice=5),"mustard seeds,curry leaves,dry red chili,turmeric,salt",
 ["Use cooked and drained beans.","Pop mustard seeds, curry leaves and chili in oil.","Toss in beans, turmeric and salt for 3 minutes. Finish with coconut and lemon."])
rec("soy_chunk_curry","Soy chunk curry","lunch,dinner",1,25,"stove",dict(soy_chunks_dry=50,onion=55,tomato=120,ginger_garlic_paste=5,oil=4.5),"cumin,coriander powder,turmeric,chili powder,garam masala,salt",
 ["Soak chunks in hot water 10 minutes and squeeze dry.","Cook onion golden, add paste, tomato and spices until oil shows.","Add chunks and 100 ml water. Simmer 8 minutes."],[JN])
rec("paneer_bhurji","Paneer bhurji","breakfast,dinner",1,12,"stove",dict(paneer_low_fat=100,onion=55,tomato=80,oil=2.5),"cumin,turmeric,chili powder,garam masala,salt",
 ["Cook onion in oil with cumin.","Add tomato and spices for 3 minutes.","Crumble in paneer and cook 3 minutes."],[JN])
MAR=dict(greek_yogurt_nonfat=80,oil=4.5,lemon_juice=15)
rec("tandoori_leg","Tandoori chicken leg","lunch,dinner",2,30,"air_fryer,stove",dict(chicken_leg_bone_in=512,ginger_garlic_paste=8,**MAR),"tandoori masala,kashmiri chili,kasuri methi,salt",
 ["Trim fat, split at the joint and cut deep slits.","Rub in the marinade. Rest 1 hour or overnight.","Air fry at 380F for 20 to 22 minutes, flip halfway, then 2 minutes at 400F."],["No tandoori masala? Use chicken masala, extra kashmiri chili, lemon and amchur."],[GF,"Raw marinated chicken keeps 2 days in the fridge. Freeze it after that."])
rec("tikka_breast","Chicken breast tikka","lunch,dinner",2,25,"air_fryer,stove",dict(chicken_breast_raw=372,greek_yogurt_nonfat=55,ginger_garlic_paste=5,oil=4.5,lemon_juice=10),"chili powder,turmeric,garam masala,cumin powder,coriander powder,salt",
 ["Cut into 1.5 inch cubes, coat and rest 30 minutes.","Air fry at 380F for 10 to 12 minutes in 2 batches. Shake halfway.","Rest 3 minutes."],safety=[GF])
rec("shawarma_leg","Shawarma chicken","lunch,dinner",2,35,"air_fryer",dict(chicken_leg_bone_in=512,greek_yogurt_nonfat=40,garlic=9,oil=4.5,lemon_juice=30),"cumin,coriander powder,paprika,turmeric,cinnamon,black pepper,salt",
 ["Slit the pieces, rub in the paste and rest 30 minutes or overnight.","Air fry at 380F for 20 to 24 minutes, flip halfway.","Pull off the bone and slice."],safety=[GF])
rec("hariyali_leg","Hariyali green chicken","lunch,dinner",2,35,"air_fryer,blender",dict(chicken_leg_bone_in=512,greek_yogurt_nonfat=60,coriander_fresh=40,garlic=12,oil=4.5,lemon_juice=15),"mint,green chili,ginger,cumin,garam masala,salt",
 ["Blend everything except the chicken.","Coat slit chicken and rest 30 minutes or more.","Air fry at 380F for 20 to 22 minutes, flip halfway."],["No mint? Use more coriander, a little spinach and kasuri methi."],[GF])
rec("malai_leg","Light malai chicken","lunch,dinner",2,35,"air_fryer",dict(chicken_leg_bone_in=512,greek_yogurt_nonfat=100,cream_heavy=15,ginger_garlic_paste=5),"cardamom,black pepper,green chili,kasuri methi,salt",
 ["Coat slit chicken and rest 2 hours or overnight.","Air fry at 380F for 20 to 22 minutes, flip halfway."],safety=[GF])
rec("kolhapuri_leg","Kolhapuri garlic chili chicken","lunch,dinner",2,35,"air_fryer,pressure_cooker",dict(chicken_leg_bone_in=512,garlic=18,oil=4.5,lemon_juice=15),"kashmiri chili,coriander powder,cumin powder,cloves,salt",
 ["Rub the paste into slit chicken. Rest under 4 hours.","Air fry at 380F for 20 to 22 minutes, flip halfway."],safety=[GF])
rec("cooker_chicken_curry","Pressure cooker chicken curry","lunch,dinner",3,45,"pressure_cooker",dict(chicken_leg_bone_in=850,onion=220,tomato=240,ginger_garlic_paste=15,oil=9),"cumin,bay leaf,cloves,cardamom,cinnamon,chicken masala,turmeric,chili powder,coriander powder,kasuri methi,salt",
 ["Cook whole spices, then onion until golden.","Add paste, then tomato and powders until oil shows.","Add chicken and stir on high 5 minutes.","Add 150 ml water, cook 2 whistles on medium and let the pressure drop on its own."],["On an electric stove, move the cooker off the hot burner after the whistles."],[GF])
rec("chilli_chicken","Chilli chicken","lunch,dinner",3,25,"stove",dict(chicken_breast_raw=460,cornstarch=12,soy_sauce=25,onion=110,mixed_veg_frozen=150,garlic=12,oil=7),"green chili,chili flakes,black pepper,lemon",
 ["Toss cubes in cornstarch and some soy. Sear on high 6 minutes. Set aside.","Cook garlic, chili and veg on high 3 minutes.","Return the chicken with the rest of the soy. Toss 2 minutes."],safety=[GF])
rec("chicken_bhuna","Chicken bhuna","lunch,dinner",3,35,"stove",dict(chicken_breast_raw=460,onion=165,tomato=240,ginger_garlic_paste=8,oil=9),"cumin,chili powder,coriander powder,turmeric,garam masala,salt",
 ["Cook onion golden with cumin.","Add paste, tomato and powders until oil shows.","Add chicken, cover and cook 12 minutes. Uncover 4 minutes until the masala clings."],safety=[GF])
rec("chicken_biryani","Air fryer chicken biryani","lunch,dinner",2,60,"air_fryer,stove",dict(chicken_breast_raw=300,rice_dry=80,onion=80,greek_yogurt_nonfat=40,mixed_veg_frozen=100,ginger_garlic_paste=4,oil=9),"bay leaf,cloves,cardamom,cinnamon,cumin,garam masala,chili powder,turmeric,salt",
 ["Rub the chicken with the powders and air fry at 390F for 11 to 13 minutes.","Brown the onion, then add whole spices and paste.","On low, stir in yogurt, veg and chicken.","Top with rice soaked 20 minutes and 160 ml water. Cook covered on lowest heat 15 minutes. Rest 10."],safety=[GF])
rec("oat_crusted_chicken","Oat crusted chicken","lunch,dinner",3,30,"air_fryer",dict(chicken_breast_raw=460,oats_dry=50,egg=50,oil=7),"chili powder,garlic powder,cumin powder,black pepper,salt",
 ["Dip strips in egg, then press into spiced crushed oats.","Air fry at 390F for 10 to 12 minutes, flip at 6."],["Use 60 g seasoned panko in place of oats and skip the salt."],[GF])
rec("creamy_chicken_pasta","Creamy garlic chicken pasta","dinner",3,30,"stove",dict(chicken_breast_raw=370,pasta_dry=150,milk_skim=150,greek_yogurt_nonfat=100,mixed_veg_frozen=150,onion=55,garlic=18,cornstarch=4,oil=4.5),"oregano,chili flakes,black pepper,lemon,salt",
 ["Boil the pasta 1 minute short and save some water.","Sear the chicken 6 minutes and set aside.","Cook onion, garlic and veg. Add milk whisked with cornstarch until thick.","Add pasta and chicken. Turn off the heat, then stir in the yogurt."],safety=[GF])
rec("tuna_rice_bowl","Tuna rice bowl","lunch,dinner",1,5,"microwave",dict(tuna_light_drained=113,rice_dry=35,mixed_veg_frozen=150,lemon_juice=10),"chili powder,salt",
 ["Heat cooked rice and veg.","Mix in tuna, lemon and spices."])
rec("tuna_yogurt_salad","Tuna yogurt salad","lunch,snack",1,5,"none",dict(tuna_light_drained=113,greek_yogurt_nonfat=50,onion=30,lemon_juice=5),"chili powder,black pepper,salt",["Mix everything. No cooking."])
rec("tofu_tikka","Air fryer tofu tikka","lunch,dinner",2,45,"air_fryer",dict(tofu_extra_firm=397,greek_yogurt_nonfat=60,ginger_garlic_paste=5,oil=4.5,lemon_juice=10),"chili powder,turmeric,garam masala,cumin powder,coriander powder,kasuri methi,salt",
 ["Press the tofu 20 minutes and cube.","Coat and rest 30 minutes.","Air fry at 390F for 14 to 16 minutes in 2 batches."],[VG,JN])
rec("chilli_tofu","Chilli tofu","lunch,dinner",2,35,"stove,air_fryer",dict(tofu_extra_firm=397,cornstarch=11,soy_sauce=17,onion=110,bell_pepper=80,garlic=12,oil=9),"ginger,green chili,chili powder,black pepper,lemon",
 ["Press 15 minutes, cube, coat with some soy and cornstarch.","Sear until golden and set aside.","Cook garlic and veg on high 3 minutes. Add soy and spices.","Return the tofu, toss, then add lemon off the heat."])
rec("tofu_bhurji","Tofu bhurji","breakfast,dinner",1,15,"stove",dict(tofu_extra_firm=200,onion=55,tomato=120,oil=4.5),"cumin,turmeric,chili powder,garam masala,salt",
 ["Cook onion soft with cumin.","Add tomato and spices for 3 minutes.","Crumble in tofu and cook 5 minutes."],[JN])
rec("palak_tofu","Palak tofu","lunch,dinner",1,25,"stove,blender",dict(tofu_extra_firm=200,spinach=150,onion=55,garlic=6,oil=4.5,greek_yogurt_nonfat=30),"ginger,chili powder,cumin powder,salt",
 ["Wilt and blend the spinach.","Cook onion, ginger and garlic. Add spinach and spices for 3 minutes.","Add seared tofu for 2 minutes. Stir in yogurt off the heat."],[VG])
rec("honey_garlic_tofu","Honey garlic tofu","lunch,dinner",2,45,"air_fryer,stove",dict(tofu_extra_firm=397,cornstarch=11,honey=21,soy_sauce=25,garlic=12,oil=9),"ginger,chili flakes,black pepper",
 ["Press, cube and coat tofu in oil and cornstarch.","Air fry at 390F for 15 to 18 minutes in 2 batches.","Simmer garlic, soy, honey and a cornstarch slurry until glossy. Toss off the heat."],["For vegan, use maple syrup in place of honey."])
rec("tofu_tomato_pasta","Crumbled tofu tomato pasta","dinner",1,50,"stove",dict(tofu_firm=454,pasta_protein_dry=56,tomato=130,onion=55,garlic=12,mixed_veg_frozen=100,bell_pepper=120,soy_sauce=6,oil=9),"chili flakes,paprika,oregano,black pepper,salt",
 ["Press firm tofu 30 minutes and crumble it.","Brown it 12 to 15 minutes and set aside.","Cook onion, garlic and tomato into a sauce. Add veg.","Toss with pasta, tofu and pasta water."],["Drop to 35 g pasta and 1 tsp oil to trim calories."])
rec("chia_pudding","Chia pudding","dessert,breakfast",1,5,"fridge",dict(chia=24,milk_skim=150,greek_yogurt_nonfat=50,berries_frozen=60),"cinnamon",["Mix chia, milk and yogurt. Chill overnight.","Top with berries."])
rec("apple_yogurt_bowl","Apple yogurt bowl","snack,dessert",1,3,"none",dict(greek_yogurt_nonfat=150,apple=180,flax_ground=7),"cinnamon",["Dice the apple and mix."])
rec("black_bean_brownies","Black bean brownies","dessert",9,35,"oven,blender",dict(black_beans_canned=250,egg=100,cocoa_powder=30,honey=60,oil=13.5),"vanilla,baking powder,salt",
 ["Heat oven to 350F.","Blend everything until smooth.","Bake in a small greased pan 20 to 25 minutes. Cool fully before cutting."])
rec("garlic_yogurt_dip","Garlic yogurt dip","side",2,10,"none",dict(greek_yogurt_nonfat=100,garlic=4,lemon_juice=10),"black pepper,mint,salt",["Mix garlic with lemon and wait 5 minutes.","Stir in yogurt and thin with water."])

# jain recipes. no root, onion or garlic. most are vegan too
RB="Red kidney beans must be boiled hard for at least 10 minutes. Never slow cook them from raw."
RC="Cool cooked rice fast and chill it within 1 hour. Reheat until steaming."
rec("besan_chilla","Besan chilla","breakfast",1,15,"stove",dict(besan=60,tomato=60,bell_pepper=40,coriander_fresh=10,oil=4.5),"cumin,turmeric,chili powder,green chili,salt",
 ["Whisk besan with 120 ml water and the spices until smooth.","Stir in finely chopped veg.","Cook thin pancakes in the oil, 2 to 3 minutes a side."])
rec("moong_chilla","Moong dal chilla","breakfast",1,25,"stove,blender",dict(moong_dal_dry=60,spinach=40,tomato=50,oil=4.5),"cumin,turmeric,green chili,hing,salt",
 ["Soak the dal 4 hours or overnight, then drain.","Blend with a little water, the chili and spices.","Stir in chopped spinach and tomato.","Cook thin pancakes in the oil, 3 minutes a side."])
rec("peas_poha","Poha with peas and peanuts","breakfast",1,15,"stove",dict(poha_dry=55,peas_frozen=70,peanuts=15,oil=4.5,lemon_juice=5,coriander_fresh=5),"mustard seeds,curry leaves,turmeric,green chili,salt",
 ["Rinse the poha and drain it well.","Fry peanuts in the oil until golden. Add mustard seeds and curry leaves.","Add peas, chili and turmeric for 3 minutes.","Fold in the poha and salt for 2 minutes. Finish with lemon and coriander."])
rec("veg_upma","Rava upma with peas and beans","breakfast",1,20,"stove",dict(semolina=50,peas_frozen=60,green_beans=50,peanuts=10,oil=4.5,lemon_juice=5),"mustard seeds,curry leaves,green chili,salt",
 ["Dry roast the semolina 4 minutes and set aside.","Pop mustard seeds, curry leaves and peanuts in the oil.","Add veg and 200 ml water. Boil until the beans are soft.","Stir in the semolina slowly. Cover on low for 3 minutes."])
rec("tomato_tofu_scramble","Tomato tofu scramble","breakfast,dinner",1,12,"stove",dict(tofu_extra_firm=200,tomato=100,bell_pepper=60,spinach=40,oil=4.5),"cumin,turmeric,chili powder,black pepper,salt",
 ["Cook cumin, tomato and pepper in the oil for 3 minutes.","Crumble in the tofu with the spices and cook 5 minutes.","Stir in the spinach until it wilts."])
rec("peanut_banana_oats","Peanut butter banana oats","breakfast",1,5,"microwave",dict(oats_dry=45,soy_milk=240,peanut_butter=16,banana=100),"cinnamon",
 ["Cook the oats in the soy milk for 2 minutes. Stir halfway.","Stir in the peanut butter.","Top with sliced banana and cinnamon."])
rec("soy_chia_pudding","Soy milk chia pudding","breakfast",1,5,"fridge",dict(chia=24,soy_milk=200,pea_protein=15,berries_frozen=80),"cinnamon",
 ["Whisk the soy milk and protein powder until smooth.","Stir in the chia. Wait 10 minutes and stir again.","Chill overnight and top with berries."])
rec("banana_protein_shake","Banana protein shake","breakfast,snack",1,5,"blender",dict(soy_milk=300,banana=100,pea_protein=30,peanut_butter=16),"cinnamon",["Blend everything until smooth."])
rec("jain_moong_dal","Moong dal with spinach","lunch,dinner",2,25,"stove",dict(moong_dal_dry=120,tomato=120,spinach=100,oil=9),"cumin,turmeric,chili powder,dry ginger powder,hing,salt",
 ["Rinse the dal and boil with turmeric and salt for 18 minutes until soft.","Fry cumin and hing in the oil. Add tomato and the other spices until soft.","Stir into the dal with the spinach. Simmer 3 minutes."])
rec("jain_toor_dal","Toor dal with zucchini","lunch,dinner",2,35,"stove,pressure_cooker",dict(toor_dal_dry=120,zucchini=150,tomato=150,oil=9),"mustard seeds,cumin,curry leaves,turmeric,chili powder,hing,salt",
 ["Rinse the dal. Pressure cook with zucchini, tomato, turmeric and 500 ml water for 4 whistles.","Pop mustard seeds, cumin, curry leaves and hing in the oil.","Pour over the dal, add salt and simmer 3 minutes."])
rec("jain_rajma","Rajma in tomato gravy","lunch,dinner",2,50,"stove,pressure_cooker",dict(kidney_beans_dry=150,tomato=300,oil=9),"cumin,coriander powder,turmeric,chili powder,dry ginger powder,garam masala,hing,salt",
 ["Soak the beans 8 hours, then drain and rinse.","Pressure cook until a bean squashes easily, about 5 whistles and 10 minutes on low.","Cook cumin, hing and tomato in the oil until the oil shows. Add the spices.","Add the beans and some cooking water. Simmer 10 minutes."],safety=[RB])
rec("jain_chana","Chickpeas in tomato gravy","lunch,dinner",2,50,"stove,pressure_cooker",dict(chickpeas_dry=150,tomato=300,oil=6.5),"cumin,coriander powder,turmeric,chili powder,amchur,dry ginger powder,hing,salt",
 ["Soak the chickpeas 8 hours, then pressure cook until soft.","Cook cumin, hing and tomato in the oil until the oil shows. Add the spices.","Add the chickpeas and simmer 10 minutes."])
rec("soy_keema_peas","Soy keema with peas","lunch,dinner",2,25,"stove",dict(soy_chunks_dry=100,peas_frozen=120,tomato=240,oil=9),"cumin,coriander powder,turmeric,chili powder,dry ginger powder,garam masala,salt",
 ["Soak the chunks in hot water 10 minutes. Squeeze dry and chop small.","Cook cumin, tomato and spices in the oil until the oil shows.","Add chunks, peas and 100 ml water. Simmer 8 minutes."])
rec("jain_tofu_tikka","Tofu tikka with peppers","lunch,dinner",2,35,"air_fryer",dict(tofu_extra_firm=397,greek_yogurt_nonfat=60,besan=15,bell_pepper=160,lemon_juice=10,oil=4.5),"chili powder,turmeric,cumin powder,coriander powder,kasuri methi,dry ginger powder,salt",
 ["Press the tofu 10 minutes and cube it.","Mix yogurt, besan, lemon, oil and spices. Coat the tofu and peppers.","Air fry at 390F for 14 to 16 minutes in 2 batches."])
rec("jain_palak_paneer","Palak paneer","lunch,dinner",2,25,"stove,blender",dict(paneer_low_fat=200,spinach=300,tomato=100,oil=4.5),"cumin,green chili,dry ginger powder,garam masala,salt",
 ["Wilt the spinach and blend it with the chili.","Cook cumin and tomato in the oil until soft. Add the spices.","Add the spinach for 3 minutes, then the paneer for 3 more."])
rec("paneer_pepper_sabzi","Paneer and pepper sabzi","lunch,dinner",2,20,"stove",dict(paneer_low_fat=200,bell_pepper=240,tomato=200,oil=4.5),"cumin,coriander powder,turmeric,chili powder,kasuri methi,salt",
 ["Cook cumin and tomato in the oil until soft. Add the spices.","Add the peppers and cook 5 minutes.","Add the paneer and cook 3 minutes."])
rec("tofu_broccoli_stir_fry","Tofu broccoli stir fry","lunch,dinner",2,25,"stove",dict(tofu_extra_firm=397,broccoli=250,bell_pepper=120,soy_sauce=25,cornstarch=11,oil=9),"dry ginger powder,chili flakes,black pepper,lemon",
 ["Cube the tofu and coat it with the cornstarch.","Sear in the oil until golden and set aside.","Cook the veg on high for 4 minutes.","Return the tofu with the soy sauce and spices. Toss 2 minutes."])
rec("bean_tomato_pasta","Black bean tomato pasta","lunch,dinner",2,25,"stove",dict(pasta_protein_dry=112,black_beans_canned=250,tomato=300,spinach=100,oil=9),"oregano,chili flakes,black pepper,salt",
 ["Boil the pasta and save some water.","Cook the tomato and spices in the oil for 8 minutes into a sauce.","Add beans and spinach for 2 minutes. Toss with the pasta."])
rec("moong_khichdi","Moong dal khichdi","lunch,dinner",2,30,"pressure_cooker",dict(moong_dal_dry=110,rice_dry=70,zucchini=100,peas_frozen=100,oil=9),"cumin,turmeric,black pepper,hing,salt",
 ["Rinse the dal and rice.","Fry cumin and hing in the oil in the cooker.","Add everything with 700 ml water. Cook 4 whistles on medium.","Let the pressure drop on its own."],safety=[RC])
rec("jain_bean_chaat","Black bean cucumber chaat","lunch,snack",1,5,"none",dict(black_beans_canned=250,tomato=80,cucumber=80,lemon_juice=10,coriander_fresh=5),"chaat masala,green chili",
 ["Rinse the beans well.","Mix everything and serve."])
rec("tofu_broccoli_bowl","Microwave tofu broccoli bowl","lunch,dinner",1,8,"microwave",dict(tofu_extra_firm=200,broccoli=170,soy_sauce=10,oil=2.5),"chili flakes,black pepper",
 ["Microwave the broccoli with a splash of water for 3 minutes.","Add cubed tofu and heat 2 minutes until hot.","Drain, then toss with soy sauce, oil and spices."])
rec("tofu_peanut_salad","Tofu peanut salad","lunch,dinner",1,10,"none",dict(tofu_extra_firm=170,cucumber=120,bell_pepper=80,cabbage=80,peanut_butter=20,soy_sauce=8,lemon_juice=15),"chili flakes",
 ["Mix peanut butter, soy sauce and lemon with a little water.","Cube the tofu and chop the veg.","Toss everything together."])

# reference math. swift must match this
ACT=dict(sedentary=1.2,light=1.375,moderate=1.55,hard=1.725)
def r10(x): return int((x+5)//10*10)
def r1(x): return int(x+0.5)
def bmi(w,h): return w/(h/100)**2
# watch calories stand in for the activity level. watches read high so 80 in 100 counts, then 10 in 100 more for digesting food
# kept between the lowest and highest activity level, so a typing mistake can not give a wild number
def burn(b,act,watch):
    if not watch: return b*ACT[act]
    return min(max((b+0.8*watch)*1.1,1.2*b),1.725*b)
def calc(sex,age,h,w,goal_w,goal,act,lift_days,flags=(),watch=None):
    f=set(flags)
    if "eating_disorder_history" in f: return dict(status="no_numbers",reason="eating_disorder_history")
    if age<18: return dict(status="blocked",reason="under_18")
    if f&{"pregnant","breastfeeding"}: return dict(status="blocked",reason="pregnant_or_breastfeeding")
    if goal=="lose" and (bmi(w,h)<18.5 or bmi(goal_w,h)<18.5): return dict(status="blocked",reason="bmi_too_low_for_loss")
    if f&{"diabetes_medication","kidney_disease","heart_disease","blood_thinner"} and "clinician_ok" not in f:
        return dict(status="needs_clinician",reason=sorted(f-{"clinician_ok"})[0])
    b=10*w+6.25*h-5*age+(5 if sex=="male" else -161); t=burn(b,act,watch); floor=1500 if sex=="male" else 1200
    note=None
    if goal=="lose":
        cal=t-min(500,0.25*t)
        if cal<floor: cal=min(floor,t); note="floor_applied"
    elif goal=="gain": cal=t+250
    else: cal=t
    cal=r10(cal); p=r1(goal_w*(1.8 if lift_days>=2 else 1.4)); ft=r1(goal_w*0.7)
    cb=max(0,r1((cal-4*p-9*ft)/4)); fb=max(25,r1(cal*14/1000)); d=t-cal
    weeks=None
    # a tiny deficit gives a silly timeline so show none under 100 a day
    if goal=="lose" and goal_w<w and d>=100: weeks=int(-(-((w-goal_w)*7700/(d*7))//1))
    return dict(status="ok",bmr=r1(b),tdee=r1(t),calories=cal,protein_g=p,fat_g=ft,carbs_g=cb,fiber_g=fb,weeks_to_goal=weeks,note=note)
C=[("male",26,168,75,68,"lose","light",4),("male",26,168,75,68,"lose","moderate",4),("female",30,160,70,60,"lose","light",2),
   ("female",45,152,58,52,"lose","sedentary",0),("male",35,178,80,80,"maintain","moderate",3),("male",22,180,65,72,"gain","hard",5),
   ("male",60,165,62,58,"lose","sedentary",0)]
V=[dict(input=dict(zip(["sex","age","height_cm","weight_kg","goal_weight_kg","goal","activity","lift_days"],c),flags=[]),expected=calc(*c)) for c in C]
base=("female",28,162,64,58,"lose","light",2)
for c,fl in [(("male",16,170,70,65,"lose","light",2),[]),(base,["pregnant"]),(base,["eating_disorder_history"]),(("female",28,170,52,48,"lose","light",2),[]),(base,["kidney_disease"]),(base,["diabetes_medication"]),(base,["diabetes_medication","clinician_ok"]),(("female",70,150,45,42,"lose","sedentary",0),[])]:
    V.append(dict(input=dict(zip(["sex","age","height_cm","weight_kg","goal_weight_kg","goal","activity","lift_days"],c),flags=fl),expected=calc(*c,fl)))

for c,x in [(("male",26,168,75,68,"lose","moderate",4),500),(("female",30,160,70,60,"lose","light",2),50),(("male",35,178,80,80,"maintain","light",3),2600),(("female",28,162,64,58,"lose","hard",2),0)]:
    V.append(dict(input=dict(zip(["sex","age","height_cm","weight_kg","goal_weight_kg","goal","activity","lift_days"],c),flags=[],watch_calories=x),expected=calc(*c,watch=x)))

os.makedirs(OUT,exist_ok=True)
for n,d in [("foods.json",dict(schema=1,units="per 100 g",diet_blocks=BLOCK,foods=foods)),("recipes.json",dict(schema=1,recipes=R)),("test_vectors.json",dict(schema=1,cases=V))]:
    json.dump(d,open(os.path.join(OUT,n),"w"),indent=1,ensure_ascii=False)
if __name__=="__main__":
    for f in foods:
        m=f["per_100g"]; e=4*m["protein_g"]+4*(m["carbs_g"]-m["fiber_g"])+2*m["fiber_g"]+9*m["fat_g"]
        if abs(e-m["cal"])>max(12,.1*m["cal"]): print("CHECK",f["id"],m["cal"],round(e))
    for r in R: p=r["per_serving"]; print(f'{r["id"]:24}{p["cal"]:5.0f}{p["protein_g"]:6}{p["carbs_g"]:6}{p["fiber_g"]:6}{p["fat_g"]:6}  ',",".join(x[:4] for x in r["allowed_diets"]))
    for v in V: print(v["input"]["sex"],v["input"]["age"],v["input"]["flags"],v["expected"])
    print(len(foods),"foods",len(R),"recipes",{d:sum(d in r["allowed_diets"] for r in R) for d in BLOCK})
