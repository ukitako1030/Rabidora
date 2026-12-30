# ラビドラ ｜ STAGE 08 の実装用素材

内蔵画像生成ツール（image_gen）で、完成イメージからゲームで動かすための素材を作成しました。

## プレイ領域

[ステージ全景](stage-08-wide.png)を元にした[背景原画](../../../art/power_hall.png)。ゲーム内では ATLAS の目と電力表示にシェーダーを使い、橋とリフトは個別に動かします。

```text
Use case: precise-object-edit. Retouch this exact in-game screenshot to create the CLEAN UNPOPULATED WORLD PLATE for the engine, matching the original framing and pixel coordinates at 1672×941. Preserve the handcrafted illustrated pixel texture and geometry as precisely as possible. Only make the following local removals and reconstruct the background in the holes.
1. Remove the two little chibi people entirely (girl in black and yellow on the left and girl in white and pink on the bridge in the middle), their little dust puffs, the yellow electrical arcs and the dialogue speech bubble. 
2. Remove both HUD corners including the whole STAGE 08 text strip and the pause button. Continue the dark machinery behind the removed HUD. Keep the entire circular monitor with amber single eye, its exact ATLAS plate, all pipes, tanks and industrial scenery.
3. Remove the whole movable luminous yellow horizontal bridge between the large left platform and the middle ledge, including its yellow light streaks and sparks. This leaves a large OPEN gap above the teal chasm, with the softly lit distant industrial towers visible continuously behind. Keep both of the surrounding permanent metal ledges in their original positions, along with the tiny lightning bolt socket on the left ledge (remove sparks above it) and the cyan computer on its opposite ledge. Maintain the two ledge top surfaces exactly at the same height. Keep the yellow circuit line in the left support.
4. Remove the small moving rectangular up-arrow elevator car at the foot of the two right vertical rails. Draw the two existing empty thin rails continuing to that floor. Keep the upper door with its pink lock, both staircases and all other scenery.
Absolutely NO people, NO bridge, no floating speech bubble or HUD. Maintain the original side-view game camera and scene crop, layout, artwork, light, navy shadows, turquoise depth, copper pipes, ledges, and pixel scale. Do not redesign. Full bleed landscape 16:9.
```

## ルナとアテナ

[二人の拡大図](stage-08-close.png)を元にした[透過スプライトシート](../../../art/partners.png)。各キャラクターに待機、操作、上昇、下降と4コマの走りを割り当てています。

```text
Use case: game asset, pixel animation sprite atlas. Adapt the two little characters INSIDE the given gameplay screenshot into a complete animation sheet. Keep the hair, outfits, faces and original super-deformed proportions of those exact two sprites. The result must be a clean cutout with an actual transparent alpha background. Square canvas, exactly FOUR equal columns and FOUR equal rows, SIXTEEN separate full-body sprites. Every cell contains exactly one character. Every character faces RIGHT in a slight 3/4 profile. No overlaps. Align feet to the same baseline in each row. Pad all four edges of every cell. The sprites must use the same pixel size, same body proportions and head size across all frames. Equally spaced centers. No ground, lettering, numbers, sparkle, shadow, labels, borders, boxes, panels, scene or any effects.
Art direction: beautiful crisp hand-pixeled tiny Japanese indie 2D video game platformer sprites. Dark plum near-black chunky pixel outline, sharp stepped jaggies and tiny carefully placed highlights, limited palette, no smooth gradients. Delightful little expressive faces, oversized head, tiny body, only two heads tall. Both have a complete set of boots. Preserve recognizability of every frame at 84px tall. This atlas is for real playable side-on animation, so each successive movement pose must be DISTINCT.

TOP TWO ROWS ONLY = LUNA. Black short bob with yellow-gold tips, little gold X hair pin and black bow with a small yellow crescent moon on it, amber eyes, short black hoodie dress trimmed in yellow with a golden sash and short coattails, chunky black boots with yellow accents.
ROW 1 Luna, left to right: (1) neutral standing idle at rest with both arms relaxed, small smile; (2) casting electricity pose leaning forward with one arm stretched out horizontally pointing right like reference (no actual sparks); (3) jumping up, knees tucked, arm up; (4) falling down, arms out, boots down.
ROW 2 Luna, left to right: four consecutive frames of one full RUN CYCLE. (1) right leg stretched way forward and left leg back, (2) passing pose with planted foot directly beneath body and other knee bent; (3) opposite leg stretched forward, opposite arm forward; (4) passing stride with knee raised. Hair trails to left.
BOTTOM TWO ROWS ONLY = ATHENA. Same height and pose sequence as the top two rows. Her long flowing pearl-white hair with pink tips and a side braid streams behind to the left, pink P hairclip, large pink eyes, white tech jacket, dark pleated skirt trimmed in neon pink, tiny white owl mascot with pink button eyes at her hip, white boots.
ROW 3 Athena: (1) neutral standing smile at rest, (2) reaching out horizontally with one hand to use a computer, (3) jumping up, (4) falling down.
ROW 4 Athena: four consecutive frames of full running cycle like row 2, legs scissoring and then passing and then switching legs, hair flowing. Match the running Athena in the screenshot.
Render ONLY the 4x4 aligned transparent sprite atlas, no HUD or level elements.
```
