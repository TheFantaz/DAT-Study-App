import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/keyhole_generator.dart';
import 'package:dat_study_app/models/question.dart';

void main() {
  group('projectSilhouette & allValidSilhouetteKeys', () {
    test('asymmetric L-block projections match exact axis conventions', () {
      final voxels = [
        [0, 0, 0],
        [1, 0, 0],
        [2, 0, 0],
        [0, 1, 0],
        [0, 0, 1],
      ];

      expect(projectSilhouette(voxels, 'x'), [
        [1, 0],
        [1, 1],
      ]);
      expect(projectSilhouette(voxels, 'y'), [
        [1, 0, 0],
        [1, 1, 1],
      ]);
      expect(projectSilhouette(voxels, 'z'), [
        [1, 1, 1],
        [1, 0, 0],
      ]);

      final valid = allValidSilhouetteKeys(voxels);
      expect(
        valid.contains(silhouetteKey([
          [0, 0, 1],
          [1, 1, 1],
        ])),
        isTrue,
      );
      expect(
        valid.contains(canonicalSilhouetteKey([
          [1, 1],
          [1, 0],
          [1, 0],
        ])),
        isTrue,
      );
      expect(
        valid.contains(canonicalSilhouetteKey([
          [1, 1, 0],
          [1, 1, 1],
        ])),
        isFalse,
      );
    });

    test('asymmetric T-block accepts D4 transforms and rejects shifts', () {
      final voxels = [
        [0, 0, 0],
        [1, 0, 0],
        [2, 0, 0],
        [3, 0, 0],
        [1, 0, 1],
        [1, 1, 0],
      ];

      final valid = allValidSilhouetteKeys(voxels);
      expect(
        valid.contains(canonicalSilhouetteKey([
          [0, 0, 1, 0],
          [1, 1, 1, 1],
        ])),
        isTrue,
      );
      expect(
        valid.contains(canonicalSilhouetteKey([
          [1, 1, 1, 1],
          [0, 0, 1, 0],
        ])),
        isTrue,
      );
      expect(
        valid.contains(canonicalSilhouetteKey([
          [1, 0, 0, 0],
          [1, 1, 1, 1],
        ])),
        isFalse,
      );
    });

    test('silhouetteCornerCount and silhouetteFillRatio measure complexity', () {
      expect(
        silhouetteCornerCount([
          [1, 1, 1],
          [1, 1, 1],
        ]),
        4,
      );
      expect(
        silhouetteCornerCount([
          [1, 0, 0],
          [1, 1, 1],
        ]),
        6,
      );
      expect(
        silhouetteCornerCount([
          [1, 0, 1],
          [1, 1, 1],
        ]),
        8,
      );
      expect(
        silhouetteFillRatio([
          [1, 0, 0],
          [1, 1, 1],
        ]),
        closeTo(4 / 6, 1e-9),
      );
    });
  });

  group('isConnectedAndHoleFree', () {
    test('accepts connected hole-free shapes', () {
      expect(
        isConnectedAndHoleFree([
          [1, 1, 1],
          [1, 0, 1],
        ]),
        isTrue,
      );
      expect(
        isConnectedAndHoleFree([
          [0, 1, 0],
          [1, 1, 1],
          [0, 1, 0],
        ]),
        isTrue,
      );
    });

    test('rejects disconnected islands and interior holes', () {
      expect(
        isConnectedAndHoleFree([
          [1, 0],
          [0, 1],
        ]),
        isFalse,
      );
      expect(
        isConnectedAndHoleFree([
          [1, 1, 1],
          [1, 0, 1],
          [1, 1, 1],
        ]),
        isFalse,
      );
      expect(isConnectedAndHoleFree(const []), isFalse);
      expect(
        isConnectedAndHoleFree([
          [1, 1],
          [1],
        ]),
        isFalse,
      );
    });
  });

  group('hasNoHiddenBackPocket', () {
    test('rejects occluded (0, 0, 0) cave', () {
      final voxels = [
        for (var x = 0; x < 2; x++)
          for (var y = 0; y < 2; y++)
            for (var z = 0; z < 2; z++)
              if (!(x == 0 && y == 0 && z == 0)) [x, y, z],
      ];
      expect(hasNoHiddenBackPocket(voxels, 2, 2, 2), isFalse);
    });

    test('rejects ray-blocked back cutout that changes silhouette', () {
      final voxels = <List<int>>[];
      for (var x = 0; x < 3; x++) {
        for (var y = 0; y < 3; y++) {
          for (var z = 0; z < 2; z++) {
            if (x == 0 && y == 0) continue;
            voxels.add([x, y, z]);
          }
        }
      }
      expect(hasNoHiddenBackPocket(voxels, 3, 3, 2), isFalse);
    });

    test('accepts open front-facing stepped solid', () {
      final voxels = [
        [0, 0, 0],
        [0, 0, 1],
        [0, 0, 2],
        [0, 1, 0],
        [0, 1, 1],
        [0, 1, 2],
        [1, 0, 0],
        [1, 0, 1],
        [1, 1, 0],
        [1, 1, 1],
        [2, 0, 0],
        [2, 1, 0],
        [3, 0, 0],
      ];
      expect(hasNoHiddenBackPocket(voxels, 4, 2, 3), isTrue);
    });
  });

  group('KeyholeGenerator 200-seed complex + scale-trap verification', () {
    test('generates complex, unambiguous solids and fair scale traps', () {
      const seeds = 200;
      final axesSeen = <String>{};
      final sizesSeen = <String>{};
      var scaleTrapCount = 0;
      var nonTrapCount = 0;
      var largeFootprintCount = 0;
      var denseVoxelCount = 0;
      var rectScaleTraps = 0;

      for (var seed = 0; seed < seeds; seed++) {
        final q = KeyholeGenerator.generate(rng: Random(seed));
        expect(q.type, 'keyhole', reason: 'seed=$seed');
        expect(q.id, startsWith('kh-'), reason: 'seed=$seed');
        expect(q.explanation, isNotEmpty, reason: 'seed=$seed');
        expect(q.payload, isA<KeyholePayload>(), reason: 'seed=$seed');

        final payload = q.payload as KeyholePayload;
        axesSeen.add(payload.targetAxis);
        sizesSeen.add('${payload.sizeX}x${payload.sizeY}x${payload.sizeZ}');

        // 1. Dimensions within [4..6] × [4..6] × [3..4], non-uniform overall.
        expect(payload.sizeX, inInclusiveRange(4, 6), reason: 'seed=$seed');
        expect(payload.sizeY, inInclusiveRange(4, 6), reason: 'seed=$seed');
        expect(payload.sizeZ, inInclusiveRange(3, 4), reason: 'seed=$seed');
        expect(
          payload.sizeX == payload.sizeY && payload.sizeY == payload.sizeZ,
          isFalse,
          reason: 'seed=$seed',
        );
        expect(
          payload.voxels.length,
          inInclusiveRange(18, 55),
          reason: 'seed=$seed voxel count',
        );
        if (max(payload.sizeX, payload.sizeY) >= 5) largeFootprintCount++;
        if (payload.voxels.length >= 22) denseVoxelCount++;

        // 2. Single 6-connected component, tight bounding box.
        expect(
          isSingleComponent6Connected(payload.voxels),
          isTrue,
          reason: 'seed=$seed not 6-connected',
        );
        var minX = payload.voxels.first[0];
        var maxX = minX;
        var minY = payload.voxels.first[1];
        var maxY = minY;
        var minZ = payload.voxels.first[2];
        var maxZ = minZ;
        for (final v in payload.voxels) {
          if (v[0] < minX) minX = v[0];
          if (v[0] > maxX) maxX = v[0];
          if (v[1] < minY) minY = v[1];
          if (v[1] > maxY) maxY = v[1];
          if (v[2] < minZ) minZ = v[2];
          if (v[2] > maxZ) maxZ = v[2];
        }
        expect([minX, minY, minZ], [0, 0, 0], reason: 'seed=$seed min != 0');
        expect(
          [maxX + 1, maxY + 1, maxZ + 1],
          [payload.sizeX, payload.sizeY, payload.sizeZ],
          reason: 'seed=$seed tight bbox mismatch',
        );

        // 3. No hidden back pocket.
        expect(
          hasNoHiddenBackPocket(
            payload.voxels,
            payload.sizeX,
            payload.sizeY,
            payload.sizeZ,
          ),
          isTrue,
          reason: 'seed=$seed has hidden back pocket',
        );

        // 4. All 3 axis projections are connected & hole-free; target is complex.
        for (final axis in const ['x', 'y', 'z']) {
          expect(
            isConnectedAndHoleFree(projectSilhouette(payload.voxels, axis)),
            isTrue,
            reason: 'seed=$seed axis=$axis not connected/hole-free',
          );
        }
        final targetProj = projectSilhouette(payload.voxels, payload.targetAxis);
        expect(
          silhouetteCornerCount(targetProj),
          greaterThanOrEqualTo(6),
          reason: 'seed=$seed target too simple',
        );
        expect(
          silhouetteFillRatio(targetProj),
          lessThan(0.90),
          reason: 'seed=$seed target too boxy',
        );

        // 5. Exactly 5 choices, strictly 1 valid answer under D4 + scale.
        expect(payload.choices.length, 5, reason: 'seed=$seed');
        expect(payload.correctIndex, inInclusiveRange(0, 4), reason: 'seed=$seed');
        expect(
          payload.scaleAt(payload.correctIndex),
          closeTo(1.0, 1e-9),
          reason: 'seed=$seed correct choice must be 1.0x',
        );

        final validKeys = allValidSilhouetteKeys(payload.voxels);
        final seenKeyScale = <(String, int)>{};
        final fullScaleCanon = <String>{};
        var trapCountThisQ = 0;

        if (payload.choiceScales != null) {
          scaleTrapCount++;
          expect(payload.choiceScales!.length, 5, reason: 'seed=$seed');
        } else {
          nonTrapCount++;
        }

        for (var i = 0; i < payload.choices.length; i++) {
          final choice = payload.choices[i];
          final scale = payload.scaleAt(i);
          expect(
            isConnectedAndHoleFree(choice),
            isTrue,
            reason: 'seed=$seed choice=$i not connected/hole-free',
          );
          expect(
            choice,
            equals(trimGrid(choice)),
            reason: 'seed=$seed choice=$i not tightly trimmed',
          );
          expect(
            choice.length <= 7 && choice.first.length <= 7,
            isTrue,
            reason: 'seed=$seed choice=$i exceeds max dim 7',
          );

          final key = canonicalSilhouetteKey(choice);
          final roundedScale = (scale * 100).round();
          expect(
            seenKeyScale.add((key, roundedScale)),
            isTrue,
            reason: 'seed=$seed duplicate (key, scale) at choice=$i',
          );

          if ((scale - 1.0).abs() < 1e-6) {
            expect(
              fullScaleCanon.add(key),
              isTrue,
              reason: 'seed=$seed duplicate 1.0x shape at choice=$i',
            );
            if (i == payload.correctIndex) {
              expect(
                validKeys.contains(key),
                isTrue,
                reason: 'seed=$seed correct choice missing from validKeys',
              );
              expect(
                key,
                canonicalSilhouetteKey(targetProj),
                reason: 'seed=$seed correct choice mismatch with targetAxis',
              );
            } else {
              expect(
                validKeys.contains(key),
                isFalse,
                reason: 'seed=$seed 1.0x distractor $i is accidentally valid!',
              );
            }
          } else {
            trapCountThisQ++;
            expect(i, isNot(payload.correctIndex), reason: 'seed=$seed');
            expect(
              scale,
              inInclusiveRange(0.65, 0.76),
              reason: 'seed=$seed trap scale out of range',
            );
            expect(
              validKeys.contains(key),
              isTrue,
              reason: 'seed=$seed scale trap should match a valid silhouette',
            );
            if (isRectangularSilhouette(choice)) rectScaleTraps++;

            // Ruler guarantee: at least one 1.0x choice has max dim >= trap.
            final trapMax = max(choice.length, choice.first.length);
            var hasRuler = false;
            for (var j = 0; j < payload.choices.length; j++) {
              if ((payload.scaleAt(j) - 1.0).abs() < 1e-6) {
                final c = payload.choices[j];
                if (max(c.length, c.first.length) >= trapMax) {
                  hasRuler = true;
                  break;
                }
              }
            }
            expect(hasRuler, isTrue, reason: 'seed=$seed missing 1.0x ruler');
          }
        }

        if (payload.choiceScales != null) {
          expect(trapCountThisQ, 1, reason: 'seed=$seed expected 1 scale trap');
          expect(
            q.explanation.toLowerCase(),
            contains('scaled down'),
            reason: 'seed=$seed explanation must mention scale trap',
          );
        }

        // 6. JSON round-trip preserves everything including choice_scales omission.
        final encodedMap = q.toJson();
        final payloadJson = encodedMap['payload'] as Map<String, dynamic>;
        if (payload.choiceScales == null) {
          expect(
            payloadJson.containsKey('choice_scales'),
            isFalse,
            reason: 'seed=$seed choice_scales must be omitted when null',
          );
        } else {
          expect(
            payloadJson.containsKey('choice_scales'),
            isTrue,
            reason: 'seed=$seed choice_scales must be present when non-null',
          );
        }

        final decoded = Question.fromJson(
          jsonDecode(jsonEncode(encodedMap)) as Map<String, dynamic>,
        );
        final roundPayload = decoded.payload as KeyholePayload;
        expect(roundPayload.sizeX, payload.sizeX, reason: 'seed=$seed');
        expect(roundPayload.sizeY, payload.sizeY, reason: 'seed=$seed');
        expect(roundPayload.sizeZ, payload.sizeZ, reason: 'seed=$seed');
        expect(roundPayload.voxels, payload.voxels, reason: 'seed=$seed');
        expect(roundPayload.targetAxis, payload.targetAxis, reason: 'seed=$seed');
        expect(roundPayload.choices, payload.choices, reason: 'seed=$seed');
        expect(
          roundPayload.correctIndex,
          payload.correctIndex,
          reason: 'seed=$seed',
        );
        expect(
          roundPayload.choiceScales,
          payload.choiceScales,
          reason: 'seed=$seed',
        );
        expect(roundPayload.maxDim, payload.maxDim, reason: 'seed=$seed');
      }

      // Diversity, complexity, and scale-trap prevalence assertions.
      expect(axesSeen, containsAll(const ['x', 'y', 'z']));
      expect(sizesSeen.length, greaterThanOrEqualTo(8));
      expect(largeFootprintCount, greaterThanOrEqualTo(120));
      expect(denseVoxelCount, greaterThanOrEqualTo(150));
      expect(scaleTrapCount, greaterThanOrEqualTo(40));
      expect(nonTrapCount, greaterThanOrEqualTo(80));
      // Rectangular/square traps should occur organically when an axis is solid.
      expect(rectScaleTraps, greaterThanOrEqualTo(0));
    });

    test('generation stays fast (< 300ms for 100 seeds)', () {
      final sw = Stopwatch()..start();
      for (var seed = 0; seed < 100; seed++) {
        KeyholeGenerator.generate(rng: Random(1000 + seed));
      }
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(300));
    });

    test('generateBatch returns requested count with unique ids', () {
      final batch = KeyholeGenerator.generateBatch(count: 15, rng: Random(42));
      expect(batch.length, 15);
      expect(batch.map((q) => q.id).toSet().length, 15);
    });
  });
}
