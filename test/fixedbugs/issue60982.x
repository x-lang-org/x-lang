// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60982.x
module main

function f(x: integer, b: boolean) -> integer {
    if x >= 1000 {
        if b {
            let a = struct { f: int64 } {}
            _ = max(0, a.f)
        }
        return max(x, 2000)
    }
    when x is {
        0 => {
            return 0
        }
        1 => {
            return 1
        }
        2 => {
            return 2
        }
        3 => {
            return 3
        }
        4 => {
            return 4
        }
        5 => {
            return 5
        }
        6 => {
            return 6
        }
        7 => {
            return 7
        }
        8 => {
            return 8
        }
        9 => {
            return 9
        }
        10 => {
            return 10
        }
        11 => {
            return 11
        }
        12 => {
            return 12
        }
        13 => {
            return 13
        }
        14 => {
            return 14
        }
        15 => {
            return 15
        }
        16 => {
            return 16
        }
        17 => {
            return 17
        }
        18 => {
            return 18
        }
        19 => {
            return 19
        }
        20 => {
            return 20
        }
        21 => {
            return 21
        }
        22 => {
            return 22
        }
        23 => {
            return 23
        }
        24 => {
            return 24
        }
        25 => {
            return 25
        }
        26 => {
            return 26
        }
        27 => {
            return 27
        }
        28 => {
            return 28
        }
        29 => {
            return 29
        }
        30 => {
            return 30
        }
        31 => {
            return 31
        }
        32 => {
            return 32
        }
        33 => {
            return 33
        }
        34 => {
            return 34
        }
        35 => {
            return 35
        }
        36 => {
            return 36
        }
        37 => {
            return 37
        }
        38 => {
            return 38
        }
        39 => {
            return 39
        }
        40 => {
            return 40
        }
        41 => {
            return 41
        }
        42 => {
            return 42
        }
        43 => {
            return 43
        }
        44 => {
            return 44
        }
        45 => {
            return 45
        }
        46 => {
            return 46
        }
        47 => {
            return 47
        }
        48 => {
            return 48
        }
        49 => {
            return 49
        }
        50 => {
            return 50
        }
        51 => {
            return 51
        }
        52 => {
            return 52
        }
        53 => {
            return 53
        }
        54 => {
            return 54
        }
        55 => {
            return 55
        }
        56 => {
            return 56
        }
        57 => {
            return 57
        }
        58 => {
            return 58
        }
        59 => {
            return 59
        }
        60 => {
            return 60
        }
        61 => {
            return 61
        }
        62 => {
            return 62
        }
        63 => {
            return 63
        }
        64 => {
            return 64
        }
        65 => {
            return 65
        }
        66 => {
            return 66
        }
        67 => {
            return 67
        }
        68 => {
            return 68
        }
        69 => {
            return 69
        }
        70 => {
            return 70
        }
        71 => {
            return 71
        }
        72 => {
            return 72
        }
        73 => {
            return 73
        }
        74 => {
            return 74
        }
        75 => {
            return 75
        }
        76 => {
            return 76
        }
        77 => {
            return 77
        }
        78 => {
            return 78
        }
        79 => {
            return 79
        }
        80 => {
            return 80
        }
        81 => {
            return 81
        }
        82 => {
            return 82
        }
        83 => {
            return 83
        }
        84 => {
            return 84
        }
        85 => {
            return 85
        }
        86 => {
            return 86
        }
        87 => {
            return 87
        }
        88 => {
            return 88
        }
        89 => {
            return 89
        }
        90 => {
            return 90
        }
        91 => {
            return 91
        }
        92 => {
            return 92
        }
        93 => {
            return 93
        }
        94 => {
            return 94
        }
        95 => {
            return 95
        }
        96 => {
            return 96
        }
        97 => {
            return 97
        }
        98 => {
            return 98
        }
        99 => {
            return 99
        }
        100 => {
            return 100
        }
        101 => {
            return 101
        }
        102 => {
            return 102
        }
        103 => {
            return 103
        }
        104 => {
            return 104
        }
        105 => {
            return 105
        }
        106 => {
            return 106
        }
        107 => {
            return 107
        }
        108 => {
            return 108
        }
        109 => {
            return 109
        }
        110 => {
            return 110
        }
        111 => {
            return 111
        }
        112 => {
            return 112
        }
        113 => {
            return 113
        }
        114 => {
            return 114
        }
        115 => {
            return 115
        }
        116 => {
            return 116
        }
        117 => {
            return 117
        }
        118 => {
            return 118
        }
        119 => {
            return 119
        }
        120 => {
            return 120
        }
        121 => {
            return 121
        }
        122 => {
            return 122
        }
        123 => {
            return 123
        }
        124 => {
            return 124
        }
        125 => {
            return 125
        }
        126 => {
            return 126
        }
        127 => {
            return 127
        }
        128 => {
            return 128
        }
        129 => {
            return 129
        }
        130 => {
            return 130
        }
        131 => {
            return 131
        }
        132 => {
            return 132
        }
        133 => {
            return 133
        }
        134 => {
            return 134
        }
        135 => {
            return 135
        }
        136 => {
            return 136
        }
        137 => {
            return 137
        }
        138 => {
            return 138
        }
        139 => {
            return 139
        }
        140 => {
            return 140
        }
        141 => {
            return 141
        }
        142 => {
            return 142
        }
        143 => {
            return 143
        }
        144 => {
            return 144
        }
        145 => {
            return 145
        }
        146 => {
            return 146
        }
        147 => {
            return 147
        }
        148 => {
            return 148
        }
        149 => {
            return 149
        }
        150 => {
            return 150
        }
        151 => {
            return 151
        }
        152 => {
            return 152
        }
        153 => {
            return 153
        }
        154 => {
            return 154
        }
        155 => {
            return 155
        }
        156 => {
            return 156
        }
        157 => {
            return 157
        }
        158 => {
            return 158
        }
        159 => {
            return 159
        }
        160 => {
            return 160
        }
        161 => {
            return 161
        }
        162 => {
            return 162
        }
        163 => {
            return 163
        }
        164 => {
            return 164
        }
        165 => {
            return 165
        }
        166 => {
            return 166
        }
        167 => {
            return 167
        }
        168 => {
            return 168
        }
        169 => {
            return 169
        }
        170 => {
            return 170
        }
        171 => {
            return 171
        }
        172 => {
            return 172
        }
        173 => {
            return 173
        }
        174 => {
            return 174
        }
        175 => {
            return 175
        }
        176 => {
            return 176
        }
        177 => {
            return 177
        }
        178 => {
            return 178
        }
        179 => {
            return 179
        }
        180 => {
            return 180
        }
        181 => {
            return 181
        }
        182 => {
            return 182
        }
        183 => {
            return 183
        }
        184 => {
            return 184
        }
        185 => {
            return 185
        }
        186 => {
            return 186
        }
        187 => {
            return 187
        }
        188 => {
            return 188
        }
        189 => {
            return 189
        }
        190 => {
            return 190
        }
        191 => {
            return 191
        }
        192 => {
            return 192
        }
        193 => {
            return 193
        }
        194 => {
            return 194
        }
        195 => {
            return 195
        }
        196 => {
            return 196
        }
        197 => {
            return 197
        }
        198 => {
            return 198
        }
        199 => {
            return 199
        }
        200 => {
            return 200
        }
        201 => {
            return 201
        }
        202 => {
            return 202
        }
        203 => {
            return 203
        }
        204 => {
            return 204
        }
        205 => {
            return 205
        }
        206 => {
            return 206
        }
        207 => {
            return 207
        }
        208 => {
            return 208
        }
        209 => {
            return 209
        }
        210 => {
            return 210
        }
        211 => {
            return 211
        }
        212 => {
            return 212
        }
        213 => {
            return 213
        }
        214 => {
            return 214
        }
        215 => {
            return 215
        }
        216 => {
            return 216
        }
        217 => {
            return 217
        }
        218 => {
            return 218
        }
        219 => {
            return 219
        }
        220 => {
            return 220
        }
        221 => {
            return 221
        }
        222 => {
            return 222
        }
        223 => {
            return 223
        }
        224 => {
            return 224
        }
        225 => {
            return 225
        }
        226 => {
            return 226
        }
        227 => {
            return 227
        }
        228 => {
            return 228
        }
        229 => {
            return 229
        }
        230 => {
            return 230
        }
        231 => {
            return 231
        }
        232 => {
            return 232
        }
        233 => {
            return 233
        }
        234 => {
            return 234
        }
        235 => {
            return 235
        }
        236 => {
            return 236
        }
        237 => {
            return 237
        }
        238 => {
            return 238
        }
        239 => {
            return 239
        }
        240 => {
            return 240
        }
        241 => {
            return 241
        }
        242 => {
            return 242
        }
        243 => {
            return 243
        }
        244 => {
            return 244
        }
        245 => {
            return 245
        }
        246 => {
            return 246
        }
        247 => {
            return 247
        }
        248 => {
            return 248
        }
        249 => {
            return 249
        }
        250 => {
            return 250
        }
        251 => {
            return 251
        }
        252 => {
            return 252
        }
        253 => {
            return 253
        }
        254 => {
            return 254
        }
        255 => {
            return 255
        }
        256 => {
            return 256
        }
        257 => {
            return 257
        }
        258 => {
            return 258
        }
        259 => {
            return 259
        }
        260 => {
            return 260
        }
        261 => {
            return 261
        }
        262 => {
            return 262
        }
        263 => {
            return 263
        }
        264 => {
            return 264
        }
        265 => {
            return 265
        }
        266 => {
            return 266
        }
        267 => {
            return 267
        }
        268 => {
            return 268
        }
        269 => {
            return 269
        }
        270 => {
            return 270
        }
        271 => {
            return 271
        }
        272 => {
            return 272
        }
        273 => {
            return 273
        }
        274 => {
            return 274
        }
        275 => {
            return 275
        }
        276 => {
            return 276
        }
        277 => {
            return 277
        }
        278 => {
            return 278
        }
        279 => {
            return 279
        }
        280 => {
            return 280
        }
        281 => {
            return 281
        }
        282 => {
            return 282
        }
        283 => {
            return 283
        }
        284 => {
            return 284
        }
        285 => {
            return 285
        }
        286 => {
            return 286
        }
        287 => {
            return 287
        }
        288 => {
            return 288
        }
        289 => {
            return 289
        }
        290 => {
            return 290
        }
        291 => {
            return 291
        }
        292 => {
            return 292
        }
        293 => {
            return 293
        }
        294 => {
            return 294
        }
        295 => {
            return 295
        }
        296 => {
            return 296
        }
        297 => {
            return 297
        }
        298 => {
            return 298
        }
        299 => {
            return 299
        }
        300 => {
            return 300
        }
        301 => {
            return 301
        }
        302 => {
            return 302
        }
        303 => {
            return 303
        }
        304 => {
            return 304
        }
        305 => {
            return 305
        }
        306 => {
            return 306
        }
        307 => {
            return 307
        }
        308 => {
            return 308
        }
        309 => {
            return 309
        }
        310 => {
            return 310
        }
        311 => {
            return 311
        }
        312 => {
            return 312
        }
        313 => {
            return 313
        }
        314 => {
            return 314
        }
        315 => {
            return 315
        }
        316 => {
            return 316
        }
        317 => {
            return 317
        }
        318 => {
            return 318
        }
        319 => {
            return 319
        }
        320 => {
            return 320
        }
        321 => {
            return 321
        }
        322 => {
            return 322
        }
        323 => {
            return 323
        }
        324 => {
            return 324
        }
        325 => {
            return 325
        }
        326 => {
            return 326
        }
        327 => {
            return 327
        }
        328 => {
            return 328
        }
        329 => {
            return 329
        }
        330 => {
            return 330
        }
        331 => {
            return 331
        }
        332 => {
            return 332
        }
        333 => {
            return 333
        }
        334 => {
            return 334
        }
        335 => {
            return 335
        }
        336 => {
            return 336
        }
        337 => {
            return 337
        }
        338 => {
            return 338
        }
        339 => {
            return 339
        }
        340 => {
            return 340
        }
        341 => {
            return 341
        }
        342 => {
            return 342
        }
        343 => {
            return 343
        }
        344 => {
            return 344
        }
        345 => {
            return 345
        }
        346 => {
            return 346
        }
        347 => {
            return 347
        }
        348 => {
            return 348
        }
        349 => {
            return 349
        }
        350 => {
            return 350
        }
        351 => {
            return 351
        }
        352 => {
            return 352
        }
        353 => {
            return 353
        }
        354 => {
            return 354
        }
        355 => {
            return 355
        }
        356 => {
            return 356
        }
        357 => {
            return 357
        }
        358 => {
            return 358
        }
        359 => {
            return 359
        }
        360 => {
            return 360
        }
        361 => {
            return 361
        }
        362 => {
            return 362
        }
        363 => {
            return 363
        }
        364 => {
            return 364
        }
        365 => {
            return 365
        }
        366 => {
            return 366
        }
        367 => {
            return 367
        }
        368 => {
            return 368
        }
        369 => {
            return 369
        }
        370 => {
            return 370
        }
        371 => {
            return 371
        }
        372 => {
            return 372
        }
        373 => {
            return 373
        }
        374 => {
            return 374
        }
        375 => {
            return 375
        }
        376 => {
            return 376
        }
        377 => {
            return 377
        }
        378 => {
            return 378
        }
        379 => {
            return 379
        }
        380 => {
            return 380
        }
        381 => {
            return 381
        }
        382 => {
            return 382
        }
        383 => {
            return 383
        }
        384 => {
            return 384
        }
        385 => {
            return 385
        }
        386 => {
            return 386
        }
        387 => {
            return 387
        }
        388 => {
            return 388
        }
        389 => {
            return 389
        }
        390 => {
            return 390
        }
        391 => {
            return 391
        }
        392 => {
            return 392
        }
        393 => {
            return 393
        }
        394 => {
            return 394
        }
        395 => {
            return 395
        }
        396 => {
            return 396
        }
        397 => {
            return 397
        }
        398 => {
            return 398
        }
        399 => {
            return 399
        }
        400 => {
            return 400
        }
        401 => {
            return 401
        }
        402 => {
            return 402
        }
        403 => {
            return 403
        }
        404 => {
            return 404
        }
        405 => {
            return 405
        }
        406 => {
            return 406
        }
        407 => {
            return 407
        }
        408 => {
            return 408
        }
        409 => {
            return 409
        }
        410 => {
            return 410
        }
        411 => {
            return 411
        }
        412 => {
            return 412
        }
        413 => {
            return 413
        }
        414 => {
            return 414
        }
        415 => {
            return 415
        }
        416 => {
            return 416
        }
        417 => {
            return 417
        }
        418 => {
            return 418
        }
        419 => {
            return 419
        }
        420 => {
            return 420
        }
        421 => {
            return 421
        }
        422 => {
            return 422
        }
        423 => {
            return 423
        }
        424 => {
            return 424
        }
        425 => {
            return 425
        }
        426 => {
            return 426
        }
        427 => {
            return 427
        }
        428 => {
            return 428
        }
        429 => {
            return 429
        }
        430 => {
            return 430
        }
        431 => {
            return 431
        }
        432 => {
            return 432
        }
        433 => {
            return 433
        }
        434 => {
            return 434
        }
        435 => {
            return 435
        }
        436 => {
            return 436
        }
        437 => {
            return 437
        }
        438 => {
            return 438
        }
        439 => {
            return 439
        }
        440 => {
            return 440
        }
        441 => {
            return 441
        }
        442 => {
            return 442
        }
        443 => {
            return 443
        }
        444 => {
            return 444
        }
        445 => {
            return 445
        }
        446 => {
            return 446
        }
        447 => {
            return 447
        }
        448 => {
            return 448
        }
        449 => {
            return 449
        }
        450 => {
            return 450
        }
        451 => {
            return 451
        }
        452 => {
            return 452
        }
        453 => {
            return 453
        }
        454 => {
            return 454
        }
        455 => {
            return 455
        }
        456 => {
            return 456
        }
        457 => {
            return 457
        }
        458 => {
            return 458
        }
        459 => {
            return 459
        }
        460 => {
            return 460
        }
        461 => {
            return 461
        }
        462 => {
            return 462
        }
        463 => {
            return 463
        }
        464 => {
            return 464
        }
        465 => {
            return 465
        }
        466 => {
            return 466
        }
        467 => {
            return 467
        }
        468 => {
            return 468
        }
        469 => {
            return 469
        }
        470 => {
            return 470
        }
        471 => {
            return 471
        }
        472 => {
            return 472
        }
        473 => {
            return 473
        }
        474 => {
            return 474
        }
        475 => {
            return 475
        }
        476 => {
            return 476
        }
        477 => {
            return 477
        }
        478 => {
            return 478
        }
        479 => {
            return 479
        }
        480 => {
            return 480
        }
        481 => {
            return 481
        }
        482 => {
            return 482
        }
        483 => {
            return 483
        }
        484 => {
            return 484
        }
        485 => {
            return 485
        }
        486 => {
            return 486
        }
        487 => {
            return 487
        }
        488 => {
            return 488
        }
        489 => {
            return 489
        }
        490 => {
            return 490
        }
        491 => {
            return 491
        }
        492 => {
            return 492
        }
        493 => {
            return 493
        }
        494 => {
            return 494
        }
        495 => {
            return 495
        }
        496 => {
            return 496
        }
        497 => {
            return 497
        }
        498 => {
            return 498
        }
        499 => {
            return 499
        }
        500 => {
            return 500
        }
        501 => {
            return 501
        }
        502 => {
            return 502
        }
        503 => {
            return 503
        }
        504 => {
            return 504
        }
        505 => {
            return 505
        }
        506 => {
            return 506
        }
        507 => {
            return 507
        }
        508 => {
            return 508
        }
        509 => {
            return 509
        }
        510 => {
            return 510
        }
        511 => {
            return 511
        }
        512 => {
            return 512
        }
        513 => {
            return 513
        }
        514 => {
            return 514
        }
        515 => {
            return 515
        }
        516 => {
            return 516
        }
        517 => {
            return 517
        }
        518 => {
            return 518
        }
        519 => {
            return 519
        }
        520 => {
            return 520
        }
        521 => {
            return 521
        }
        522 => {
            return 522
        }
        523 => {
            return 523
        }
        524 => {
            return 524
        }
        525 => {
            return 525
        }
        526 => {
            return 526
        }
        527 => {
            return 527
        }
        528 => {
            return 528
        }
        529 => {
            return 529
        }
        530 => {
            return 530
        }
        531 => {
            return 531
        }
        532 => {
            return 532
        }
        533 => {
            return 533
        }
        534 => {
            return 534
        }
        535 => {
            return 535
        }
        536 => {
            return 536
        }
        537 => {
            return 537
        }
        538 => {
            return 538
        }
        539 => {
            return 539
        }
        540 => {
            return 540
        }
        541 => {
            return 541
        }
        542 => {
            return 542
        }
        543 => {
            return 543
        }
        544 => {
            return 544
        }
        545 => {
            return 545
        }
        546 => {
            return 546
        }
        547 => {
            return 547
        }
        548 => {
            return 548
        }
        549 => {
            return 549
        }
        550 => {
            return 550
        }
        551 => {
            return 551
        }
        552 => {
            return 552
        }
        553 => {
            return 553
        }
        554 => {
            return 554
        }
        555 => {
            return 555
        }
        556 => {
            return 556
        }
        557 => {
            return 557
        }
        558 => {
            return 558
        }
        559 => {
            return 559
        }
        560 => {
            return 560
        }
        561 => {
            return 561
        }
        562 => {
            return 562
        }
        563 => {
            return 563
        }
        564 => {
            return 564
        }
        565 => {
            return 565
        }
        566 => {
            return 566
        }
        567 => {
            return 567
        }
        568 => {
            return 568
        }
        569 => {
            return 569
        }
        570 => {
            return 570
        }
        571 => {
            return 571
        }
        572 => {
            return 572
        }
        573 => {
            return 573
        }
        574 => {
            return 574
        }
        575 => {
            return 575
        }
        576 => {
            return 576
        }
        577 => {
            return 577
        }
        578 => {
            return 578
        }
        579 => {
            return 579
        }
        580 => {
            return 580
        }
        581 => {
            return 581
        }
        582 => {
            return 582
        }
        583 => {
            return 583
        }
        584 => {
            return 584
        }
        585 => {
            return 585
        }
        586 => {
            return 586
        }
        587 => {
            return 587
        }
        588 => {
            return 588
        }
        589 => {
            return 589
        }
        590 => {
            return 590
        }
        591 => {
            return 591
        }
        592 => {
            return 592
        }
        593 => {
            return 593
        }
        594 => {
            return 594
        }
        595 => {
            return 595
        }
        596 => {
            return 596
        }
        597 => {
            return 597
        }
        598 => {
            return 598
        }
        599 => {
            return 599
        }
        600 => {
            return 600
        }
        601 => {
            return 601
        }
        602 => {
            return 602
        }
        603 => {
            return 603
        }
        604 => {
            return 604
        }
        605 => {
            return 605
        }
        606 => {
            return 606
        }
        607 => {
            return 607
        }
        608 => {
            return 608
        }
        609 => {
            return 609
        }
        610 => {
            return 610
        }
        611 => {
            return 611
        }
        612 => {
            return 612
        }
        613 => {
            return 613
        }
        614 => {
            return 614
        }
        615 => {
            return 615
        }
        616 => {
            return 616
        }
        617 => {
            return 617
        }
        618 => {
            return 618
        }
        619 => {
            return 619
        }
        620 => {
            return 620
        }
        621 => {
            return 621
        }
        622 => {
            return 622
        }
        623 => {
            return 623
        }
        624 => {
            return 624
        }
        625 => {
            return 625
        }
        626 => {
            return 626
        }
        627 => {
            return 627
        }
        628 => {
            return 628
        }
        629 => {
            return 629
        }
        630 => {
            return 630
        }
        631 => {
            return 631
        }
        632 => {
            return 632
        }
        633 => {
            return 633
        }
        634 => {
            return 634
        }
        635 => {
            return 635
        }
        636 => {
            return 636
        }
        637 => {
            return 637
        }
        638 => {
            return 638
        }
        639 => {
            return 639
        }
        640 => {
            return 640
        }
        641 => {
            return 641
        }
        642 => {
            return 642
        }
        643 => {
            return 643
        }
        644 => {
            return 644
        }
        645 => {
            return 645
        }
        646 => {
            return 646
        }
        647 => {
            return 647
        }
        648 => {
            return 648
        }
        649 => {
            return 649
        }
        650 => {
            return 650
        }
        651 => {
            return 651
        }
        652 => {
            return 652
        }
        653 => {
            return 653
        }
        654 => {
            return 654
        }
        655 => {
            return 655
        }
        656 => {
            return 656
        }
        657 => {
            return 657
        }
        658 => {
            return 658
        }
        659 => {
            return 659
        }
        660 => {
            return 660
        }
        661 => {
            return 661
        }
        662 => {
            return 662
        }
        663 => {
            return 663
        }
        664 => {
            return 664
        }
        665 => {
            return 665
        }
        666 => {
            return 666
        }
        667 => {
            return 667
        }
        668 => {
            return 668
        }
        669 => {
            return 669
        }
        670 => {
            return 670
        }
        671 => {
            return 671
        }
        672 => {
            return 672
        }
        673 => {
            return 673
        }
        674 => {
            return 674
        }
        675 => {
            return 675
        }
        676 => {
            return 676
        }
        677 => {
            return 677
        }
        678 => {
            return 678
        }
        679 => {
            return 679
        }
        680 => {
            return 680
        }
        681 => {
            return 681
        }
        682 => {
            return 682
        }
        683 => {
            return 683
        }
        684 => {
            return 684
        }
        685 => {
            return 685
        }
        686 => {
            return 686
        }
        687 => {
            return 687
        }
        688 => {
            return 688
        }
        689 => {
            return 689
        }
        690 => {
            return 690
        }
        691 => {
            return 691
        }
        692 => {
            return 692
        }
        693 => {
            return 693
        }
        694 => {
            return 694
        }
        695 => {
            return 695
        }
        696 => {
            return 696
        }
        697 => {
            return 697
        }
        698 => {
            return 698
        }
        699 => {
            return 699
        }
        700 => {
            return 700
        }
        701 => {
            return 701
        }
        702 => {
            return 702
        }
        703 => {
            return 703
        }
        704 => {
            return 704
        }
        705 => {
            return 705
        }
        706 => {
            return 706
        }
        707 => {
            return 707
        }
        708 => {
            return 708
        }
        709 => {
            return 709
        }
        710 => {
            return 710
        }
        711 => {
            return 711
        }
        712 => {
            return 712
        }
        713 => {
            return 713
        }
        714 => {
            return 714
        }
        715 => {
            return 715
        }
        716 => {
            return 716
        }
        717 => {
            return 717
        }
        718 => {
            return 718
        }
        719 => {
            return 719
        }
        720 => {
            return 720
        }
        721 => {
            return 721
        }
        722 => {
            return 722
        }
        723 => {
            return 723
        }
        724 => {
            return 724
        }
        725 => {
            return 725
        }
        726 => {
            return 726
        }
        727 => {
            return 727
        }
        728 => {
            return 728
        }
        729 => {
            return 729
        }
        730 => {
            return 730
        }
        731 => {
            return 731
        }
        732 => {
            return 732
        }
        733 => {
            return 733
        }
        734 => {
            return 734
        }
        735 => {
            return 735
        }
        736 => {
            return 736
        }
        737 => {
            return 737
        }
        738 => {
            return 738
        }
        739 => {
            return 739
        }
        740 => {
            return 740
        }
        741 => {
            return 741
        }
        742 => {
            return 742
        }
        743 => {
            return 743
        }
        744 => {
            return 744
        }
        745 => {
            return 745
        }
        746 => {
            return 746
        }
        747 => {
            return 747
        }
        748 => {
            return 748
        }
        749 => {
            return 749
        }
        750 => {
            return 750
        }
        751 => {
            return 751
        }
        752 => {
            return 752
        }
        753 => {
            return 753
        }
        754 => {
            return 754
        }
        755 => {
            return 755
        }
        756 => {
            return 756
        }
        757 => {
            return 757
        }
        758 => {
            return 758
        }
        759 => {
            return 759
        }
        760 => {
            return 760
        }
        761 => {
            return 761
        }
        762 => {
            return 762
        }
        763 => {
            return 763
        }
        764 => {
            return 764
        }
        765 => {
            return 765
        }
        766 => {
            return 766
        }
        767 => {
            return 767
        }
        768 => {
            return 768
        }
        769 => {
            return 769
        }
        770 => {
            return 770
        }
        771 => {
            return 771
        }
        772 => {
            return 772
        }
        773 => {
            return 773
        }
        774 => {
            return 774
        }
        775 => {
            return 775
        }
        776 => {
            return 776
        }
        777 => {
            return 777
        }
        778 => {
            return 778
        }
        779 => {
            return 779
        }
        780 => {
            return 780
        }
        781 => {
            return 781
        }
        782 => {
            return 782
        }
        783 => {
            return 783
        }
        784 => {
            return 784
        }
        785 => {
            return 785
        }
        786 => {
            return 786
        }
        787 => {
            return 787
        }
        788 => {
            return 788
        }
        789 => {
            return 789
        }
        790 => {
            return 790
        }
        791 => {
            return 791
        }
        792 => {
            return 792
        }
        793 => {
            return 793
        }
        794 => {
            return 794
        }
        795 => {
            return 795
        }
        796 => {
            return 796
        }
        797 => {
            return 797
        }
        798 => {
            return 798
        }
        799 => {
            return 799
        }
        800 => {
            return 800
        }
        801 => {
            return 801
        }
        802 => {
            return 802
        }
        803 => {
            return 803
        }
        804 => {
            return 804
        }
        805 => {
            return 805
        }
        806 => {
            return 806
        }
        807 => {
            return 807
        }
        808 => {
            return 808
        }
        809 => {
            return 809
        }
        810 => {
            return 810
        }
        811 => {
            return 811
        }
        812 => {
            return 812
        }
        813 => {
            return 813
        }
        814 => {
            return 814
        }
        815 => {
            return 815
        }
        816 => {
            return 816
        }
        817 => {
            return 817
        }
        818 => {
            return 818
        }
        819 => {
            return 819
        }
        820 => {
            return 820
        }
        821 => {
            return 821
        }
        822 => {
            return 822
        }
        823 => {
            return 823
        }
        824 => {
            return 824
        }
        825 => {
            return 825
        }
        826 => {
            return 826
        }
        827 => {
            return 827
        }
        828 => {
            return 828
        }
        829 => {
            return 829
        }
        830 => {
            return 830
        }
        831 => {
            return 831
        }
        832 => {
            return 832
        }
        833 => {
            return 833
        }
        834 => {
            return 834
        }
        835 => {
            return 835
        }
        836 => {
            return 836
        }
        837 => {
            return 837
        }
        838 => {
            return 838
        }
        839 => {
            return 839
        }
        840 => {
            return 840
        }
        841 => {
            return 841
        }
        842 => {
            return 842
        }
        843 => {
            return 843
        }
        844 => {
            return 844
        }
        845 => {
            return 845
        }
        846 => {
            return 846
        }
        847 => {
            return 847
        }
        848 => {
            return 848
        }
        849 => {
            return 849
        }
        850 => {
            return 850
        }
        851 => {
            return 851
        }
        852 => {
            return 852
        }
        853 => {
            return 853
        }
        854 => {
            return 854
        }
        855 => {
            return 855
        }
        856 => {
            return 856
        }
        857 => {
            return 857
        }
        858 => {
            return 858
        }
        859 => {
            return 859
        }
        860 => {
            return 860
        }
        861 => {
            return 861
        }
        862 => {
            return 862
        }
        863 => {
            return 863
        }
        864 => {
            return 864
        }
        865 => {
            return 865
        }
        866 => {
            return 866
        }
        867 => {
            return 867
        }
        868 => {
            return 868
        }
        869 => {
            return 869
        }
        870 => {
            return 870
        }
        871 => {
            return 871
        }
        872 => {
            return 872
        }
        873 => {
            return 873
        }
        874 => {
            return 874
        }
        875 => {
            return 875
        }
        876 => {
            return 876
        }
        877 => {
            return 877
        }
        878 => {
            return 878
        }
        879 => {
            return 879
        }
        880 => {
            return 880
        }
        881 => {
            return 881
        }
        882 => {
            return 882
        }
        883 => {
            return 883
        }
        884 => {
            return 884
        }
        885 => {
            return 885
        }
        886 => {
            return 886
        }
        887 => {
            return 887
        }
        888 => {
            return 888
        }
        889 => {
            return 889
        }
        890 => {
            return 890
        }
        891 => {
            return 891
        }
        892 => {
            return 892
        }
        893 => {
            return 893
        }
        894 => {
            return 894
        }
        895 => {
            return 895
        }
        896 => {
            return 896
        }
        897 => {
            return 897
        }
        898 => {
            return 898
        }
        899 => {
            return 899
        }
        900 => {
            return 900
        }
        901 => {
            return 901
        }
        902 => {
            return 902
        }
        903 => {
            return 903
        }
        904 => {
            return 904
        }
        905 => {
            return 905
        }
        906 => {
            return 906
        }
        907 => {
            return 907
        }
        908 => {
            return 908
        }
        909 => {
            return 909
        }
        910 => {
            return 910
        }
        911 => {
            return 911
        }
        912 => {
            return 912
        }
        913 => {
            return 913
        }
        914 => {
            return 914
        }
        915 => {
            return 915
        }
        916 => {
            return 916
        }
        917 => {
            return 917
        }
        918 => {
            return 918
        }
        919 => {
            return 919
        }
        920 => {
            return 920
        }
        921 => {
            return 921
        }
        922 => {
            return 922
        }
        923 => {
            return 923
        }
        924 => {
            return 924
        }
        925 => {
            return 925
        }
        926 => {
            return 926
        }
        927 => {
            return 927
        }
        928 => {
            return 928
        }
        929 => {
            return 929
        }
        930 => {
            return 930
        }
        931 => {
            return 931
        }
        932 => {
            return 932
        }
        933 => {
            return 933
        }
        934 => {
            return 934
        }
        935 => {
            return 935
        }
        936 => {
            return 936
        }
        937 => {
            return 937
        }
        938 => {
            return 938
        }
        939 => {
            return 939
        }
        940 => {
            return 940
        }
        941 => {
            return 941
        }
        942 => {
            return 942
        }
        943 => {
            return 943
        }
        944 => {
            return 944
        }
        945 => {
            return 945
        }
        946 => {
            return 946
        }
        947 => {
            return 947
        }
        948 => {
            return 948
        }
        949 => {
            return 949
        }
        950 => {
            return 950
        }
        951 => {
            return 951
        }
        952 => {
            return 952
        }
        953 => {
            return 953
        }
        954 => {
            return 954
        }
        955 => {
            return 955
        }
        956 => {
            return 956
        }
        957 => {
            return 957
        }
        958 => {
            return 958
        }
        959 => {
            return 959
        }
        960 => {
            return 960
        }
        961 => {
            return 961
        }
        962 => {
            return 962
        }
        963 => {
            return 963
        }
        964 => {
            return 964
        }
        965 => {
            return 965
        }
        966 => {
            return 966
        }
        967 => {
            return 967
        }
        968 => {
            return 968
        }
        969 => {
            return 969
        }
        970 => {
            return 970
        }
        971 => {
            return 971
        }
        972 => {
            return 972
        }
        973 => {
            return 973
        }
        974 => {
            return 974
        }
        975 => {
            return 975
        }
        976 => {
            return 976
        }
        977 => {
            return 977
        }
        978 => {
            return 978
        }
        979 => {
            return 979
        }
        980 => {
            return 980
        }
        981 => {
            return 981
        }
        982 => {
            return 982
        }
        983 => {
            return 983
        }
        984 => {
            return 984
        }
        985 => {
            return 985
        }
        986 => {
            return 986
        }
        987 => {
            return 987
        }
        988 => {
            return 988
        }
        989 => {
            return 989
        }
        990 => {
            return 990
        }
        991 => {
            return 991
        }
        992 => {
            return 992
        }
        993 => {
            return 993
        }
        994 => {
            return 994
        }
        995 => {
            return 995
        }
        996 => {
            return 996
        }
        997 => {
            return 997
        }
        998 => {
            return 998
        }
        999 => {
            return 999
        }
    }
    return 0
}
