Put your rigged models here:

  monkey.glb    used for every NPC monkey
  grinner.glb   (optional) used for the AI Grinner. If missing, monkey.glb is
                reused, made bigger and darker.

.gltf and .fbx also work (monkey.gltf / monkey.fbx).

Arms and head do NOT need to be separate meshes. Ripping works by shrinking the
head / arm BONES to nothing, so the model just needs a skeleton with a head bone
and left/right arm bones (names like Head, LeftArm / arm.L / upperarm_r ...).

If the game says "Model: no bone for ..." the bone names weren't recognised:
set HEAD_BONE / ARM_L_BONE / ARM_R_BONE at the top of monkey_model.gd, or send
the model to Claude and ask for it to be matched.

Model facing / size: see MODEL_YAW_DEG, AUTO_FIT, TARGET_HEIGHT in monkey_model.gd.

Animation: you do not have to animate anything. Without animations in the file the
game swings the arm bones in code. If the file has animations named walk / idle
(or a single animation), those play instead.
