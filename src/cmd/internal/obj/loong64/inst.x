// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/internal/obj/loong64/inst.x
module loong64

import cmd.internal.obj

export const AABSD: obj::As = 14351

export const AABSF: obj::As = 14352

export const AADD: obj::As = 14353

export const AADDD: obj::As = 14354

export const AADDF: obj::As = 14355

export const AADDW: obj::As = 14356

export const AAND: obj::As = 14357

export const ABEQ: obj::As = 14358

export const ABGEZ: obj::As = 14359

export const ABLEZ: obj::As = 14360

export const ABGTZ: obj::As = 14361

export const ABLTZ: obj::As = 14362

export const ABFPF: obj::As = 14363

export const ABFPT: obj::As = 14364

export const ABNE: obj::As = 14365

export const ABREAK: obj::As = 14366

export const ACMPEQD: obj::As = 14367

export const ACMPEQF: obj::As = 14368

export const ACMPGED: obj::As = 14369

export const ACMPGEF: obj::As = 14370

export const ACMPGTD: obj::As = 14371

export const ACMPGTF: obj::As = 14372

export const ALU12_IW: obj::As = 14373

export const ALU32_ID: obj::As = 14374

export const ALU52_ID: obj::As = 14375

export const APCALAU12_I: obj::As = 14376

export const APCADDU12_I: obj::As = 14377

export const AJIRL: obj::As = 14378

export const ABGE: obj::As = 14379

export const ABLT: obj::As = 14380

export const ABLTU: obj::As = 14381

export const ABGEU: obj::As = 14382

export const ADIV: obj::As = 14383

export const ADIVD: obj::As = 14384

export const ADIVF: obj::As = 14385

export const ADIVU: obj::As = 14386

export const ADIVW: obj::As = 14387

export const ADIVWU: obj::As = 14388

export const ALUI: obj::As = 14389

export const AMOVB: obj::As = 14390

export const AMOVBU: obj::As = 14391

export const AMOVD: obj::As = 14392

export const AMOVDF: obj::As = 14393

export const AMOVDW: obj::As = 14394

export const AMOVF: obj::As = 14395

export const AMOVFD: obj::As = 14396

export const AMOVFW: obj::As = 14397

export const AMOVH: obj::As = 14398

export const AMOVHU: obj::As = 14399

export const AMOVW: obj::As = 14400

export const AMOVWD: obj::As = 14401

export const AMOVWF: obj::As = 14402

export const AMUL: obj::As = 14403

export const AMULD: obj::As = 14404

export const AMULF: obj::As = 14405

export const AMULH: obj::As = 14406

export const AMULHU: obj::As = 14407

export const AMULW: obj::As = 14408

export const ANEGD: obj::As = 14409

export const ANEGF: obj::As = 14410

export const ANEGW: obj::As = 14411

export const ANEGV: obj::As = 14412

export const ANOOP: obj::As = 14413

export const ANOR: obj::As = 14414

export const AOR: obj::As = 14415

export const AREM: obj::As = 14416

export const AREMW: obj::As = 14417

export const AREMU: obj::As = 14418

export const AREMWU: obj::As = 14419

export const ARFE: obj::As = 14420

export const ASGT: obj::As = 14421

export const ASGTU: obj::As = 14422

export const ASLL: obj::As = 14423

export const ASQRTD: obj::As = 14424

export const ASQRTF: obj::As = 14425

export const ASRA: obj::As = 14426

export const ASRL: obj::As = 14427

export const AROTR: obj::As = 14428

export const ASUB: obj::As = 14429

export const ASUBD: obj::As = 14430

export const ASUBF: obj::As = 14431

export const ASUBW: obj::As = 14432

export const ADBAR: obj::As = 14433

export const ASYSCALL: obj::As = 14434

export const ATEQ: obj::As = 14435

export const ATNE: obj::As = 14436

export const AWORD: obj::As = 14437

export const AXOR: obj::As = 14438

export const AMASKEQZ: obj::As = 14439

export const AMASKNEZ: obj::As = 14440

// 64-bit
export const AMOVV: obj::As = 14441

export const ASLLV: obj::As = 14442

export const ASRAV: obj::As = 14443

export const ASRLV: obj::As = 14444

export const AROTRV: obj::As = 14445

export const ADIVV: obj::As = 14446

export const ADIVVU: obj::As = 14447

export const AREMV: obj::As = 14448

export const AREMVU: obj::As = 14449

export const AMULV: obj::As = 14450

export const AMULVU: obj::As = 14451

export const AMULHV: obj::As = 14452

export const AMULHVU: obj::As = 14453

export const AADDV: obj::As = 14454

export const AADDVU: obj::As = 14455

export const ASUBV: obj::As = 14456

export const ASUBVU: obj::As = 14457

// 64-bit FP
export const ATRUNCFV: obj::As = 14458

export const ATRUNCDV: obj::As = 14459

export const ATRUNCFW: obj::As = 14460

export const ATRUNCDW: obj::As = 14461

export const AMOVWU: obj::As = 14462

export const AMOVFV: obj::As = 14463

export const AMOVDV: obj::As = 14464

export const AMOVVF: obj::As = 14465

export const AMOVVD: obj::As = 14466

// 2.2.1.2
export const AADDV16: obj::As = 14467

// 2.2.1.3
export const AALSLW: obj::As = 14468

export const AALSLWU: obj::As = 14469

export const AALSLV: obj::As = 14470

// 2.2.1.8
export const AORN: obj::As = 14471

export const AANDN: obj::As = 14472

// 2.2.1.12
export const AMULWVW: obj::As = 14473

export const AMULWVWU: obj::As = 14474

// 2.2.7. Atomic Memory Access Instructions
export const AAMSWAPB: obj::As = 14475

export const AAMSWAPH: obj::As = 14476

export const AAMSWAPW: obj::As = 14477

export const AAMSWAPV: obj::As = 14478

export const AAMCASB: obj::As = 14479

export const AAMCASH: obj::As = 14480

export const AAMCASW: obj::As = 14481

export const AAMCASV: obj::As = 14482

export const AAMADDW: obj::As = 14483

export const AAMADDV: obj::As = 14484

export const AAMANDW: obj::As = 14485

export const AAMANDV: obj::As = 14486

export const AAMORW: obj::As = 14487

export const AAMORV: obj::As = 14488

export const AAMXORW: obj::As = 14489

export const AAMXORV: obj::As = 14490

export const AAMMAXW: obj::As = 14491

export const AAMMAXV: obj::As = 14492

export const AAMMINW: obj::As = 14493

export const AAMMINV: obj::As = 14494

export const AAMMAXWU: obj::As = 14495

export const AAMMAXVU: obj::As = 14496

export const AAMMINWU: obj::As = 14497

export const AAMMINVU: obj::As = 14498

export const AAMSWAPDBB: obj::As = 14499

export const AAMSWAPDBH: obj::As = 14500

export const AAMSWAPDBW: obj::As = 14501

export const AAMSWAPDBV: obj::As = 14502

export const AAMCASDBB: obj::As = 14503

export const AAMCASDBH: obj::As = 14504

export const AAMCASDBW: obj::As = 14505

export const AAMCASDBV: obj::As = 14506

export const AAMADDDBW: obj::As = 14507

export const AAMADDDBV: obj::As = 14508

export const AAMANDDBW: obj::As = 14509

export const AAMANDDBV: obj::As = 14510

export const AAMORDBW: obj::As = 14511

export const AAMORDBV: obj::As = 14512

export const AAMXORDBW: obj::As = 14513

export const AAMXORDBV: obj::As = 14514

export const AAMMAXDBW: obj::As = 14515

export const AAMMAXDBV: obj::As = 14516

export const AAMMINDBW: obj::As = 14517

export const AAMMINDBV: obj::As = 14518

export const AAMMAXDBWU: obj::As = 14519

export const AAMMAXDBVU: obj::As = 14520

export const AAMMINDBWU: obj::As = 14521

export const AAMMINDBVU: obj::As = 14522

export const ALL: obj::As = 14523

export const ALLW: obj::As = 14524

export const ALLV: obj::As = 14525

export const ASC: obj::As = 14526

export const ASCW: obj::As = 14527

export const ASCV: obj::As = 14528

export const ASCQ: obj::As = 14529

export const ALLACQW: obj::As = 14530

export const ALLACQV: obj::As = 14531

export const ASCRELW: obj::As = 14532

export const ASCRELV: obj::As = 14533

// 2.2.3.1
export const AEXTWB: obj::As = 14534

export const AEXTWH: obj::As = 14535

// 2.2.3.2
export const ACLOW: obj::As = 14536

export const ACLOV: obj::As = 14537

export const ACLZW: obj::As = 14538

export const ACLZV: obj::As = 14539

export const ACTOW: obj::As = 14540

export const ACTOV: obj::As = 14541

export const ACTZW: obj::As = 14542

export const ACTZV: obj::As = 14543

// 2.2.3.4
export const AREVBV: obj::As = 14544

export const AREVB2_W: obj::As = 14545

export const AREVB4_H: obj::As = 14546

export const AREVB2_H: obj::As = 14547

// 2.2.3.5
export const AREVH2_W: obj::As = 14548

export const AREVHV: obj::As = 14549

// 2.2.3.6
export const ABITREV4_B: obj::As = 14550

export const ABITREV8_B: obj::As = 14551

// 2.2.3.7
export const ABITREVW: obj::As = 14552

export const ABITREVV: obj::As = 14553

// 2.2.3.8
export const ABSTRINSW: obj::As = 14554

export const ABSTRINSV: obj::As = 14555

// 2.2.3.9
export const ABSTRPICKW: obj::As = 14556

export const ABSTRPICKV: obj::As = 14557

// 2.2.5.3
export const AMOVWP: obj::As = 14558

export const AMOVVP: obj::As = 14559

// 2.2.5.4. Prefetch Instructions
export const APRELD: obj::As = 14560

export const APRELDX: obj::As = 14561

// 2.2.9. CRC Check Instructions
export const ACRCWBW: obj::As = 14562

export const ACRCWHW: obj::As = 14563

export const ACRCWWW: obj::As = 14564

export const ACRCWVW: obj::As = 14565

export const ACRCCWBW: obj::As = 14566

export const ACRCCWHW: obj::As = 14567

export const ACRCCWWW: obj::As = 14568

export const ACRCCWVW: obj::As = 14569

// 2.2.10. Other Miscellaneous Instructions
export const ARDTIMELW: obj::As = 14570

export const ARDTIMEHW: obj::As = 14571

export const ARDTIMED: obj::As = 14572

export const ACPUCFG: obj::As = 14573

// 3.2.1.2
export const AFMADDF: obj::As = 14574

export const AFMADDD: obj::As = 14575

export const AFMSUBF: obj::As = 14576

export const AFMSUBD: obj::As = 14577

export const AFNMADDF: obj::As = 14578

export const AFNMADDD: obj::As = 14579

export const AFNMSUBF: obj::As = 14580

export const AFNMSUBD: obj::As = 14581

// 3.2.1.3
export const AFMINF: obj::As = 14582

export const AFMIND: obj::As = 14583

export const AFMAXF: obj::As = 14584

export const AFMAXD: obj::As = 14585

// 3.2.1.4
export const AFMAXAF: obj::As = 14586

export const AFMAXAD: obj::As = 14587

export const AFMINAF: obj::As = 14588

export const AFMINAD: obj::As = 14589

// 3.2.1.7
export const AFCOPYSGF: obj::As = 14590

export const AFCOPYSGD: obj::As = 14591

export const AFSCALEBF: obj::As = 14592

export const AFSCALEBD: obj::As = 14593

export const AFLOGBF: obj::As = 14594

export const AFLOGBD: obj::As = 14595

// 3.2.1.8
export const AFCLASSF: obj::As = 14596

export const AFCLASSD: obj::As = 14597

// 3.2.3.2
export const AFFINTFW: obj::As = 14598

export const AFFINTFV: obj::As = 14599

export const AFFINTDW: obj::As = 14600

export const AFFINTDV: obj::As = 14601

export const AFTINTWF: obj::As = 14602

export const AFTINTWD: obj::As = 14603

export const AFTINTVF: obj::As = 14604

export const AFTINTVD: obj::As = 14605

// 3.2.3.3
export const AFTINTRPWF: obj::As = 14606

export const AFTINTRPWD: obj::As = 14607

export const AFTINTRPVF: obj::As = 14608

export const AFTINTRPVD: obj::As = 14609

export const AFTINTRMWF: obj::As = 14610

export const AFTINTRMWD: obj::As = 14611

export const AFTINTRMVF: obj::As = 14612

export const AFTINTRMVD: obj::As = 14613

export const AFTINTRZWF: obj::As = 14614

export const AFTINTRZWD: obj::As = 14615

export const AFTINTRZVF: obj::As = 14616

export const AFTINTRZVD: obj::As = 14617

export const AFTINTRNEWF: obj::As = 14618

export const AFTINTRNEWD: obj::As = 14619

export const AFTINTRNEVF: obj::As = 14620

export const AFTINTRNEVD: obj::As = 14621

// 3.2.3.4
export const AFRINTF: obj::As = 14622

export const AFRINTD: obj::As = 14623

// 3.2.4.2
export const AFSEL: obj::As = 14624

// LSX and LASX memory access instructions
export const AVMOVQ: obj::As = 14625

export const AXVMOVQ: obj::As = 14626

// LSX and LASX arithmetic instructions
export const AVADDB: obj::As = 14627

export const AVADDH: obj::As = 14628

export const AVADDW: obj::As = 14629

export const AVADDV: obj::As = 14630

export const AVADDQ: obj::As = 14631

export const AXVADDB: obj::As = 14632

export const AXVADDH: obj::As = 14633

export const AXVADDW: obj::As = 14634

export const AXVADDV: obj::As = 14635

export const AXVADDQ: obj::As = 14636

export const AVSUBB: obj::As = 14637

export const AVSUBH: obj::As = 14638

export const AVSUBW: obj::As = 14639

export const AVSUBV: obj::As = 14640

export const AVSUBQ: obj::As = 14641

export const AXVSUBB: obj::As = 14642

export const AXVSUBH: obj::As = 14643

export const AXVSUBW: obj::As = 14644

export const AXVSUBV: obj::As = 14645

export const AXVSUBQ: obj::As = 14646

export const AVADDBU: obj::As = 14647

export const AVADDHU: obj::As = 14648

export const AVADDWU: obj::As = 14649

export const AVADDVU: obj::As = 14650

export const AVSUBBU: obj::As = 14651

export const AVSUBHU: obj::As = 14652

export const AVSUBWU: obj::As = 14653

export const AVSUBVU: obj::As = 14654

export const AXVADDBU: obj::As = 14655

export const AXVADDHU: obj::As = 14656

export const AXVADDWU: obj::As = 14657

export const AXVADDVU: obj::As = 14658

export const AXVSUBBU: obj::As = 14659

export const AXVSUBHU: obj::As = 14660

export const AXVSUBWU: obj::As = 14661

export const AXVSUBVU: obj::As = 14662

export const AVSADDB: obj::As = 14663

export const AVSADDH: obj::As = 14664

export const AVSADDW: obj::As = 14665

export const AVSADDV: obj::As = 14666

export const AVSSUBB: obj::As = 14667

export const AVSSUBH: obj::As = 14668

export const AVSSUBW: obj::As = 14669

export const AVSSUBV: obj::As = 14670

export const AVSADDBU: obj::As = 14671

export const AVSADDHU: obj::As = 14672

export const AVSADDWU: obj::As = 14673

export const AVSADDVU: obj::As = 14674

export const AVSSUBBU: obj::As = 14675

export const AVSSUBHU: obj::As = 14676

export const AVSSUBWU: obj::As = 14677

export const AVSSUBVU: obj::As = 14678

export const AXVSADDB: obj::As = 14679

export const AXVSADDH: obj::As = 14680

export const AXVSADDW: obj::As = 14681

export const AXVSADDV: obj::As = 14682

export const AXVSSUBB: obj::As = 14683

export const AXVSSUBH: obj::As = 14684

export const AXVSSUBW: obj::As = 14685

export const AXVSSUBV: obj::As = 14686

export const AXVSADDBU: obj::As = 14687

export const AXVSADDHU: obj::As = 14688

export const AXVSADDWU: obj::As = 14689

export const AXVSADDVU: obj::As = 14690

export const AXVSSUBBU: obj::As = 14691

export const AXVSSUBHU: obj::As = 14692

export const AXVSSUBWU: obj::As = 14693

export const AXVSSUBVU: obj::As = 14694

// LSX and LASX Bit-manipulation Instructions
export const AVANDB: obj::As = 14695

export const AVORB: obj::As = 14696

export const AVXORB: obj::As = 14697

export const AVNORB: obj::As = 14698

export const AXVANDB: obj::As = 14699

export const AXVORB: obj::As = 14700

export const AXVXORB: obj::As = 14701

export const AXVNORB: obj::As = 14702

export const AVANDV: obj::As = 14703

export const AVORV: obj::As = 14704

export const AVXORV: obj::As = 14705

export const AVNORV: obj::As = 14706

export const AVANDNV: obj::As = 14707

export const AVORNV: obj::As = 14708

export const AXVANDV: obj::As = 14709

export const AXVORV: obj::As = 14710

export const AXVXORV: obj::As = 14711

export const AXVNORV: obj::As = 14712

export const AXVANDNV: obj::As = 14713

export const AXVORNV: obj::As = 14714

export const AVPCNTB: obj::As = 14715

export const AVPCNTH: obj::As = 14716

export const AVPCNTW: obj::As = 14717

export const AVPCNTV: obj::As = 14718

export const AXVPCNTB: obj::As = 14719

export const AXVPCNTH: obj::As = 14720

export const AXVPCNTW: obj::As = 14721

export const AXVPCNTV: obj::As = 14722

export const AVBITCLRB: obj::As = 14723

export const AVBITCLRH: obj::As = 14724

export const AVBITCLRW: obj::As = 14725

export const AVBITCLRV: obj::As = 14726

export const AVBITSETB: obj::As = 14727

export const AVBITSETH: obj::As = 14728

export const AVBITSETW: obj::As = 14729

export const AVBITSETV: obj::As = 14730

export const AVBITREVB: obj::As = 14731

export const AVBITREVH: obj::As = 14732

export const AVBITREVW: obj::As = 14733

export const AVBITREVV: obj::As = 14734

export const AXVBITCLRB: obj::As = 14735

export const AXVBITCLRH: obj::As = 14736

export const AXVBITCLRW: obj::As = 14737

export const AXVBITCLRV: obj::As = 14738

export const AXVBITSETB: obj::As = 14739

export const AXVBITSETH: obj::As = 14740

export const AXVBITSETW: obj::As = 14741

export const AXVBITSETV: obj::As = 14742

export const AXVBITREVB: obj::As = 14743

export const AXVBITREVH: obj::As = 14744

export const AXVBITREVW: obj::As = 14745

export const AXVBITREVV: obj::As = 14746

// LSX and LASX integer comparison instruction
export const AVSEQB: obj::As = 14747

export const AXVSEQB: obj::As = 14748

export const AVSEQH: obj::As = 14749

export const AXVSEQH: obj::As = 14750

export const AVSEQW: obj::As = 14751

export const AXVSEQW: obj::As = 14752

export const AVSEQV: obj::As = 14753

export const AXVSEQV: obj::As = 14754

export const AVSLTB: obj::As = 14755

export const AVSLTH: obj::As = 14756

export const AVSLTW: obj::As = 14757

export const AVSLTV: obj::As = 14758

export const AVSLTBU: obj::As = 14759

export const AVSLTHU: obj::As = 14760

export const AVSLTWU: obj::As = 14761

export const AVSLTVU: obj::As = 14762

export const AXVSLTB: obj::As = 14763

export const AXVSLTH: obj::As = 14764

export const AXVSLTW: obj::As = 14765

export const AXVSLTV: obj::As = 14766

export const AXVSLTBU: obj::As = 14767

export const AXVSLTHU: obj::As = 14768

export const AXVSLTWU: obj::As = 14769

export const AXVSLTVU: obj::As = 14770

// LSX and LASX integer div and mod instructions
export const AVDIVB: obj::As = 14771

export const AVDIVH: obj::As = 14772

export const AVDIVW: obj::As = 14773

export const AVDIVV: obj::As = 14774

export const AVDIVBU: obj::As = 14775

export const AVDIVHU: obj::As = 14776

export const AVDIVWU: obj::As = 14777

export const AVDIVVU: obj::As = 14778

export const AVMODB: obj::As = 14779

export const AVMODH: obj::As = 14780

export const AVMODW: obj::As = 14781

export const AVMODV: obj::As = 14782

export const AVMODBU: obj::As = 14783

export const AVMODHU: obj::As = 14784

export const AVMODWU: obj::As = 14785

export const AVMODVU: obj::As = 14786

export const AXVDIVB: obj::As = 14787

export const AXVDIVH: obj::As = 14788

export const AXVDIVW: obj::As = 14789

export const AXVDIVV: obj::As = 14790

export const AXVDIVBU: obj::As = 14791

export const AXVDIVHU: obj::As = 14792

export const AXVDIVWU: obj::As = 14793

export const AXVDIVVU: obj::As = 14794

export const AXVMODB: obj::As = 14795

export const AXVMODH: obj::As = 14796

export const AXVMODW: obj::As = 14797

export const AXVMODV: obj::As = 14798

export const AXVMODBU: obj::As = 14799

export const AXVMODHU: obj::As = 14800

export const AXVMODWU: obj::As = 14801

export const AXVMODVU: obj::As = 14802

// LSX and LASX shift operation instructions
export const AVSLLB: obj::As = 14803

export const AVSLLH: obj::As = 14804

export const AVSLLW: obj::As = 14805

export const AVSLLV: obj::As = 14806

export const AVSRLB: obj::As = 14807

export const AVSRLH: obj::As = 14808

export const AVSRLW: obj::As = 14809

export const AVSRLV: obj::As = 14810

export const AVSRAB: obj::As = 14811

export const AVSRAH: obj::As = 14812

export const AVSRAW: obj::As = 14813

export const AVSRAV: obj::As = 14814

export const AVROTRB: obj::As = 14815

export const AVROTRH: obj::As = 14816

export const AVROTRW: obj::As = 14817

export const AVROTRV: obj::As = 14818

export const AXVSLLB: obj::As = 14819

export const AXVSLLH: obj::As = 14820

export const AXVSLLW: obj::As = 14821

export const AXVSLLV: obj::As = 14822

export const AXVSRLB: obj::As = 14823

export const AXVSRLH: obj::As = 14824

export const AXVSRLW: obj::As = 14825

export const AXVSRLV: obj::As = 14826

export const AXVSRAB: obj::As = 14827

export const AXVSRAH: obj::As = 14828

export const AXVSRAW: obj::As = 14829

export const AXVSRAV: obj::As = 14830

export const AXVROTRB: obj::As = 14831

export const AXVROTRH: obj::As = 14832

export const AXVROTRW: obj::As = 14833

export const AXVROTRV: obj::As = 14834

// LSX and LASX move and shuffle instructions
export const AVILVLB: obj::As = 14835

export const AVILVLH: obj::As = 14836

export const AVILVLW: obj::As = 14837

export const AVILVLV: obj::As = 14838

export const AVILVHB: obj::As = 14839

export const AVILVHH: obj::As = 14840

export const AVILVHW: obj::As = 14841

export const AVILVHV: obj::As = 14842

export const AXVILVLB: obj::As = 14843

export const AXVILVLH: obj::As = 14844

export const AXVILVLW: obj::As = 14845

export const AXVILVLV: obj::As = 14846

export const AXVILVHB: obj::As = 14847

export const AXVILVHH: obj::As = 14848

export const AXVILVHW: obj::As = 14849

export const AXVILVHV: obj::As = 14850

// LSX and LASX integer mul instructions
export const AVMULB: obj::As = 14851

export const AVMULH: obj::As = 14852

export const AVMULW: obj::As = 14853

export const AVMULV: obj::As = 14854

export const AVMUHB: obj::As = 14855

export const AVMUHH: obj::As = 14856

export const AVMUHW: obj::As = 14857

export const AVMUHV: obj::As = 14858

export const AVMUHBU: obj::As = 14859

export const AVMUHHU: obj::As = 14860

export const AVMUHWU: obj::As = 14861

export const AVMUHVU: obj::As = 14862

export const AXVMULB: obj::As = 14863

export const AXVMULH: obj::As = 14864

export const AXVMULW: obj::As = 14865

export const AXVMULV: obj::As = 14866

export const AXVMUHB: obj::As = 14867

export const AXVMUHH: obj::As = 14868

export const AXVMUHW: obj::As = 14869

export const AXVMUHV: obj::As = 14870

export const AXVMUHBU: obj::As = 14871

export const AXVMUHHU: obj::As = 14872

export const AXVMUHWU: obj::As = 14873

export const AXVMUHVU: obj::As = 14874

// LSX and LASX floating point instructions
export const AVFSQRTF: obj::As = 14875

export const AVFSQRTD: obj::As = 14876

export const AVFRECIPF: obj::As = 14877

export const AVFRECIPD: obj::As = 14878

export const AVFRSQRTF: obj::As = 14879

export const AVFRSQRTD: obj::As = 14880

export const AXVFSQRTF: obj::As = 14881

export const AXVFSQRTD: obj::As = 14882

export const AXVFRECIPF: obj::As = 14883

export const AXVFRECIPD: obj::As = 14884

export const AXVFRSQRTF: obj::As = 14885

export const AXVFRSQRTD: obj::As = 14886

export const AVADDF: obj::As = 14887

export const AVADDD: obj::As = 14888

export const AVSUBF: obj::As = 14889

export const AVSUBD: obj::As = 14890

export const AVMULF: obj::As = 14891

export const AVMULD: obj::As = 14892

export const AVDIVF: obj::As = 14893

export const AVDIVD: obj::As = 14894

export const AXVADDF: obj::As = 14895

export const AXVADDD: obj::As = 14896

export const AXVSUBF: obj::As = 14897

export const AXVSUBD: obj::As = 14898

export const AXVMULF: obj::As = 14899

export const AXVMULD: obj::As = 14900

export const AXVDIVF: obj::As = 14901

export const AXVDIVD: obj::As = 14902

export const AVFCLASSF: obj::As = 14903

export const AVFCLASSD: obj::As = 14904

export const AXVFCLASSF: obj::As = 14905

export const AXVFCLASSD: obj::As = 14906

// LSX and LASX floating point conversion instructions
export const AVFRINTRNEF: obj::As = 14907

export const AVFRINTRNED: obj::As = 14908

export const AVFRINTRZF: obj::As = 14909

export const AVFRINTRZD: obj::As = 14910

export const AVFRINTRPF: obj::As = 14911

export const AVFRINTRPD: obj::As = 14912

export const AVFRINTRMF: obj::As = 14913

export const AVFRINTRMD: obj::As = 14914

export const AVFRINTF: obj::As = 14915

export const AVFRINTD: obj::As = 14916

export const AXVFRINTRNEF: obj::As = 14917

export const AXVFRINTRNED: obj::As = 14918

export const AXVFRINTRZF: obj::As = 14919

export const AXVFRINTRZD: obj::As = 14920

export const AXVFRINTRPF: obj::As = 14921

export const AXVFRINTRPD: obj::As = 14922

export const AXVFRINTRMF: obj::As = 14923

export const AXVFRINTRMD: obj::As = 14924

export const AXVFRINTF: obj::As = 14925

export const AXVFRINTD: obj::As = 14926

// LSX and LASX integer neg instructions
export const AVNEGB: obj::As = 14927

export const AVNEGH: obj::As = 14928

export const AVNEGW: obj::As = 14929

export const AVNEGV: obj::As = 14930

export const AXVNEGB: obj::As = 14931

export const AXVNEGH: obj::As = 14932

export const AXVNEGW: obj::As = 14933

export const AXVNEGV: obj::As = 14934

// LSX and LASX mul instructions that operate on even or odd positions
export const AVMULWEVHB: obj::As = 14935

export const AVMULWEVWH: obj::As = 14936

export const AVMULWEVVW: obj::As = 14937

export const AVMULWEVQV: obj::As = 14938

export const AVMULWODHB: obj::As = 14939

export const AVMULWODWH: obj::As = 14940

export const AVMULWODVW: obj::As = 14941

export const AVMULWODQV: obj::As = 14942

export const AVMULWEVHBU: obj::As = 14943

export const AVMULWEVWHU: obj::As = 14944

export const AVMULWEVVWU: obj::As = 14945

export const AVMULWEVQVU: obj::As = 14946

export const AVMULWODHBU: obj::As = 14947

export const AVMULWODWHU: obj::As = 14948

export const AVMULWODVWU: obj::As = 14949

export const AVMULWODQVU: obj::As = 14950

export const AXVMULWEVHB: obj::As = 14951

export const AXVMULWEVWH: obj::As = 14952

export const AXVMULWEVVW: obj::As = 14953

export const AXVMULWEVQV: obj::As = 14954

export const AXVMULWODHB: obj::As = 14955

export const AXVMULWODWH: obj::As = 14956

export const AXVMULWODVW: obj::As = 14957

export const AXVMULWODQV: obj::As = 14958

export const AXVMULWEVHBU: obj::As = 14959

export const AXVMULWEVWHU: obj::As = 14960

export const AXVMULWEVVWU: obj::As = 14961

export const AXVMULWEVQVU: obj::As = 14962

export const AXVMULWODHBU: obj::As = 14963

export const AXVMULWODWHU: obj::As = 14964

export const AXVMULWODVWU: obj::As = 14965

export const AXVMULWODQVU: obj::As = 14966

export const AVMULWEVHBUB: obj::As = 14967

export const AVMULWEVWHUH: obj::As = 14968

export const AVMULWEVVWUW: obj::As = 14969

export const AVMULWEVQVUV: obj::As = 14970

export const AVMULWODHBUB: obj::As = 14971

export const AVMULWODWHUH: obj::As = 14972

export const AVMULWODVWUW: obj::As = 14973

export const AVMULWODQVUV: obj::As = 14974

export const AXVMULWEVHBUB: obj::As = 14975

export const AXVMULWEVWHUH: obj::As = 14976

export const AXVMULWEVVWUW: obj::As = 14977

export const AXVMULWEVQVUV: obj::As = 14978

export const AXVMULWODHBUB: obj::As = 14979

export const AXVMULWODWHUH: obj::As = 14980

export const AXVMULWODVWUW: obj::As = 14981

export const AXVMULWODQVUV: obj::As = 14982

export const AVADDWEVHB: obj::As = 14983

export const AVADDWEVWH: obj::As = 14984

export const AVADDWEVVW: obj::As = 14985

export const AVADDWEVQV: obj::As = 14986

export const AVSUBWEVHB: obj::As = 14987

export const AVSUBWEVWH: obj::As = 14988

export const AVSUBWEVVW: obj::As = 14989

export const AVSUBWEVQV: obj::As = 14990

export const AVADDWODHB: obj::As = 14991

export const AVADDWODWH: obj::As = 14992

export const AVADDWODVW: obj::As = 14993

export const AVADDWODQV: obj::As = 14994

export const AVSUBWODHB: obj::As = 14995

export const AVSUBWODWH: obj::As = 14996

export const AVSUBWODVW: obj::As = 14997

export const AVSUBWODQV: obj::As = 14998

export const AXVADDWEVHB: obj::As = 14999

export const AXVADDWEVWH: obj::As = 15000

export const AXVADDWEVVW: obj::As = 15001

export const AXVADDWEVQV: obj::As = 15002

export const AXVSUBWEVHB: obj::As = 15003

export const AXVSUBWEVWH: obj::As = 15004

export const AXVSUBWEVVW: obj::As = 15005

export const AXVSUBWEVQV: obj::As = 15006

export const AXVADDWODHB: obj::As = 15007

export const AXVADDWODWH: obj::As = 15008

export const AXVADDWODVW: obj::As = 15009

export const AXVADDWODQV: obj::As = 15010

export const AXVSUBWODHB: obj::As = 15011

export const AXVSUBWODWH: obj::As = 15012

export const AXVSUBWODVW: obj::As = 15013

export const AXVSUBWODQV: obj::As = 15014

export const AVADDWEVHBU: obj::As = 15015

export const AVADDWEVWHU: obj::As = 15016

export const AVADDWEVVWU: obj::As = 15017

export const AVADDWEVQVU: obj::As = 15018

export const AVSUBWEVHBU: obj::As = 15019

export const AVSUBWEVWHU: obj::As = 15020

export const AVSUBWEVVWU: obj::As = 15021

export const AVSUBWEVQVU: obj::As = 15022

export const AVADDWODHBU: obj::As = 15023

export const AVADDWODWHU: obj::As = 15024

export const AVADDWODVWU: obj::As = 15025

export const AVADDWODQVU: obj::As = 15026

export const AVSUBWODHBU: obj::As = 15027

export const AVSUBWODWHU: obj::As = 15028

export const AVSUBWODVWU: obj::As = 15029

export const AVSUBWODQVU: obj::As = 15030

export const AXVADDWEVHBU: obj::As = 15031

export const AXVADDWEVWHU: obj::As = 15032

export const AXVADDWEVVWU: obj::As = 15033

export const AXVADDWEVQVU: obj::As = 15034

export const AXVSUBWEVHBU: obj::As = 15035

export const AXVSUBWEVWHU: obj::As = 15036

export const AXVSUBWEVVWU: obj::As = 15037

export const AXVSUBWEVQVU: obj::As = 15038

export const AXVADDWODHBU: obj::As = 15039

export const AXVADDWODWHU: obj::As = 15040

export const AXVADDWODVWU: obj::As = 15041

export const AXVADDWODQVU: obj::As = 15042

export const AXVSUBWODHBU: obj::As = 15043

export const AXVSUBWODWHU: obj::As = 15044

export const AXVSUBWODVWU: obj::As = 15045

export const AXVSUBWODQVU: obj::As = 15046

export const AVMADDB: obj::As = 15047

export const AVMADDH: obj::As = 15048

export const AVMADDW: obj::As = 15049

export const AVMADDV: obj::As = 15050

export const AVMSUBB: obj::As = 15051

export const AVMSUBH: obj::As = 15052

export const AVMSUBW: obj::As = 15053

export const AVMSUBV: obj::As = 15054

export const AXVMADDB: obj::As = 15055

export const AXVMADDH: obj::As = 15056

export const AXVMADDW: obj::As = 15057

export const AXVMADDV: obj::As = 15058

export const AXVMSUBB: obj::As = 15059

export const AXVMSUBH: obj::As = 15060

export const AXVMSUBW: obj::As = 15061

export const AXVMSUBV: obj::As = 15062

export const AVMADDWEVHB: obj::As = 15063

export const AVMADDWEVWH: obj::As = 15064

export const AVMADDWEVVW: obj::As = 15065

export const AVMADDWEVQV: obj::As = 15066

export const AVMADDWODHB: obj::As = 15067

export const AVMADDWODWH: obj::As = 15068

export const AVMADDWODVW: obj::As = 15069

export const AVMADDWODQV: obj::As = 15070

export const AVMADDWEVHBU: obj::As = 15071

export const AVMADDWEVWHU: obj::As = 15072

export const AVMADDWEVVWU: obj::As = 15073

export const AVMADDWEVQVU: obj::As = 15074

export const AVMADDWODHBU: obj::As = 15075

export const AVMADDWODWHU: obj::As = 15076

export const AVMADDWODVWU: obj::As = 15077

export const AVMADDWODQVU: obj::As = 15078

export const AVMADDWEVHBUB: obj::As = 15079

export const AVMADDWEVWHUH: obj::As = 15080

export const AVMADDWEVVWUW: obj::As = 15081

export const AVMADDWEVQVUV: obj::As = 15082

export const AVMADDWODHBUB: obj::As = 15083

export const AVMADDWODWHUH: obj::As = 15084

export const AVMADDWODVWUW: obj::As = 15085

export const AVMADDWODQVUV: obj::As = 15086

export const AXVMADDWEVHB: obj::As = 15087

export const AXVMADDWEVWH: obj::As = 15088

export const AXVMADDWEVVW: obj::As = 15089

export const AXVMADDWEVQV: obj::As = 15090

export const AXVMADDWODHB: obj::As = 15091

export const AXVMADDWODWH: obj::As = 15092

export const AXVMADDWODVW: obj::As = 15093

export const AXVMADDWODQV: obj::As = 15094

export const AXVMADDWEVHBU: obj::As = 15095

export const AXVMADDWEVWHU: obj::As = 15096

export const AXVMADDWEVVWU: obj::As = 15097

export const AXVMADDWEVQVU: obj::As = 15098

export const AXVMADDWODHBU: obj::As = 15099

export const AXVMADDWODWHU: obj::As = 15100

export const AXVMADDWODVWU: obj::As = 15101

export const AXVMADDWODQVU: obj::As = 15102

export const AXVMADDWEVHBUB: obj::As = 15103

export const AXVMADDWEVWHUH: obj::As = 15104

export const AXVMADDWEVVWUW: obj::As = 15105

export const AXVMADDWEVQVUV: obj::As = 15106

export const AXVMADDWODHBUB: obj::As = 15107

export const AXVMADDWODWHUH: obj::As = 15108

export const AXVMADDWODVWUW: obj::As = 15109

export const AXVMADDWODQVUV: obj::As = 15110

export const AVSHUF4_IB: obj::As = 15111

export const AVSHUF4_IH: obj::As = 15112

export const AVSHUF4_IW: obj::As = 15113

export const AVSHUF4_IV: obj::As = 15114

export const AXVSHUF4_IB: obj::As = 15115

export const AXVSHUF4_IH: obj::As = 15116

export const AXVSHUF4_IW: obj::As = 15117

export const AXVSHUF4_IV: obj::As = 15118

export const AVSHUFB: obj::As = 15119

export const AVSHUFH: obj::As = 15120

export const AVSHUFW: obj::As = 15121

export const AVSHUFV: obj::As = 15122

export const AXVSHUFB: obj::As = 15123

export const AXVSHUFH: obj::As = 15124

export const AXVSHUFW: obj::As = 15125

export const AXVSHUFV: obj::As = 15126

export const AVPERMIW: obj::As = 15127

export const AXVPERMIW: obj::As = 15128

export const AXVPERMIV: obj::As = 15129

export const AXVPERMIQ: obj::As = 15130

export const AVEXTRINSB: obj::As = 15131

export const AVEXTRINSH: obj::As = 15132

export const AVEXTRINSW: obj::As = 15133

export const AVEXTRINSV: obj::As = 15134

export const AXVEXTRINSB: obj::As = 15135

export const AXVEXTRINSH: obj::As = 15136

export const AXVEXTRINSW: obj::As = 15137

export const AXVEXTRINSV: obj::As = 15138

export const AVSETEQV: obj::As = 15139

export const AVSETNEV: obj::As = 15140

export const AVSETANYEQB: obj::As = 15141

export const AVSETANYEQH: obj::As = 15142

export const AVSETANYEQW: obj::As = 15143

export const AVSETANYEQV: obj::As = 15144

export const AVSETALLNEB: obj::As = 15145

export const AVSETALLNEH: obj::As = 15146

export const AVSETALLNEW: obj::As = 15147

export const AVSETALLNEV: obj::As = 15148

export const AXVSETEQV: obj::As = 15149

export const AXVSETNEV: obj::As = 15150

export const AXVSETANYEQB: obj::As = 15151

export const AXVSETANYEQH: obj::As = 15152

export const AXVSETANYEQW: obj::As = 15153

export const AXVSETANYEQV: obj::As = 15154

export const AXVSETALLNEB: obj::As = 15155

export const AXVSETALLNEH: obj::As = 15156

export const AXVSETALLNEW: obj::As = 15157

export const AXVSETALLNEV: obj::As = 15158

export const ALAST: obj::As = 15159

// aliases
export const AJMP = obj::AJMP

export const AJAL = obj::ACALL

export const ARET = obj::ARET
