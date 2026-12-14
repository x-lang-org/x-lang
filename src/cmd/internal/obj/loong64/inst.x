// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/inst.go
module loong64

import cmd.internal.obj

export const AABSD = 14351

export const AABSF = 14352

export const AADD = 14353

export const AADDD = 14354

export const AADDF = 14355

export const AADDW = 14356

export const AAND = 14357

export const ABEQ = 14358

export const ABGEZ = 14359

export const ABLEZ = 14360

export const ABGTZ = 14361

export const ABLTZ = 14362

export const ABFPF = 14363

export const ABFPT = 14364

export const ABNE = 14365

export const ABREAK = 14366

export const ACMPEQD = 14367

export const ACMPEQF = 14368

export const ACMPGED = 14369

export const ACMPGEF = 14370

export const ACMPGTD = 14371

export const ACMPGTF = 14372

export const ALU12_IW = 14373

export const ALU32_ID = 14374

export const ALU52_ID = 14375

export const APCALAU12_I = 14376

export const APCADDU12_I = 14377

export const AJIRL = 14378

export const ABGE = 14379

export const ABLT = 14380

export const ABLTU = 14381

export const ABGEU = 14382

export const ADIV = 14383

export const ADIVD = 14384

export const ADIVF = 14385

export const ADIVU = 14386

export const ADIVW = 14387

export const ADIVWU = 14388

export const ALUI = 14389

export const AMOVB = 14390

export const AMOVBU = 14391

export const AMOVD = 14392

export const AMOVDF = 14393

export const AMOVDW = 14394

export const AMOVF = 14395

export const AMOVFD = 14396

export const AMOVFW = 14397

export const AMOVH = 14398

export const AMOVHU = 14399

export const AMOVW = 14400

export const AMOVWD = 14401

export const AMOVWF = 14402

export const AMUL = 14403

export const AMULD = 14404

export const AMULF = 14405

export const AMULH = 14406

export const AMULHU = 14407

export const AMULW = 14408

export const ANEGD = 14409

export const ANEGF = 14410

export const ANEGW = 14411

export const ANEGV = 14412

export const ANOOP = 14413

export const ANOR = 14414

export const AOR = 14415

export const AREM = 14416

export const AREMW = 14417

export const AREMU = 14418

export const AREMWU = 14419

export const ARFE = 14420

export const ASGT = 14421

export const ASGTU = 14422

export const ASLL = 14423

export const ASQRTD = 14424

export const ASQRTF = 14425

export const ASRA = 14426

export const ASRL = 14427

export const AROTR = 14428

export const ASUB = 14429

export const ASUBD = 14430

export const ASUBF = 14431

export const ASUBW = 14432

export const ADBAR = 14433

export const ASYSCALL = 14434

export const ATEQ = 14435

export const ATNE = 14436

export const AWORD = 14437

export const AXOR = 14438

export const AMASKEQZ = 14439

export const AMASKNEZ = 14440

// 64-bit
export const AMOVV = 14441

export const ASLLV = 14442

export const ASRAV = 14443

export const ASRLV = 14444

export const AROTRV = 14445

export const ADIVV = 14446

export const ADIVVU = 14447

export const AREMV = 14448

export const AREMVU = 14449

export const AMULV = 14450

export const AMULVU = 14451

export const AMULHV = 14452

export const AMULHVU = 14453

export const AADDV = 14454

export const AADDVU = 14455

export const ASUBV = 14456

export const ASUBVU = 14457

// 64-bit FP
export const ATRUNCFV = 14458

export const ATRUNCDV = 14459

export const ATRUNCFW = 14460

export const ATRUNCDW = 14461

export const AMOVWU = 14462

export const AMOVFV = 14463

export const AMOVDV = 14464

export const AMOVVF = 14465

export const AMOVVD = 14466

// 2.2.1.2
export const AADDV16 = 14467

// 2.2.1.3
export const AALSLW = 14468

export const AALSLWU = 14469

export const AALSLV = 14470

// 2.2.1.8
export const AORN = 14471

export const AANDN = 14472

// 2.2.1.12
export const AMULWVW = 14473

export const AMULWVWU = 14474

// 2.2.7. Atomic Memory Access Instructions
export const AAMSWAPB = 14475

export const AAMSWAPH = 14476

export const AAMSWAPW = 14477

export const AAMSWAPV = 14478

export const AAMCASB = 14479

export const AAMCASH = 14480

export const AAMCASW = 14481

export const AAMCASV = 14482

export const AAMADDW = 14483

export const AAMADDV = 14484

export const AAMANDW = 14485

export const AAMANDV = 14486

export const AAMORW = 14487

export const AAMORV = 14488

export const AAMXORW = 14489

export const AAMXORV = 14490

export const AAMMAXW = 14491

export const AAMMAXV = 14492

export const AAMMINW = 14493

export const AAMMINV = 14494

export const AAMMAXWU = 14495

export const AAMMAXVU = 14496

export const AAMMINWU = 14497

export const AAMMINVU = 14498

export const AAMSWAPDBB = 14499

export const AAMSWAPDBH = 14500

export const AAMSWAPDBW = 14501

export const AAMSWAPDBV = 14502

export const AAMCASDBB = 14503

export const AAMCASDBH = 14504

export const AAMCASDBW = 14505

export const AAMCASDBV = 14506

export const AAMADDDBW = 14507

export const AAMADDDBV = 14508

export const AAMANDDBW = 14509

export const AAMANDDBV = 14510

export const AAMORDBW = 14511

export const AAMORDBV = 14512

export const AAMXORDBW = 14513

export const AAMXORDBV = 14514

export const AAMMAXDBW = 14515

export const AAMMAXDBV = 14516

export const AAMMINDBW = 14517

export const AAMMINDBV = 14518

export const AAMMAXDBWU = 14519

export const AAMMAXDBVU = 14520

export const AAMMINDBWU = 14521

export const AAMMINDBVU = 14522

export const ALL = 14523

export const ALLW = 14524

export const ALLV = 14525

export const ASC = 14526

export const ASCW = 14527

export const ASCV = 14528

export const ASCQ = 14529

export const ALLACQW = 14530

export const ALLACQV = 14531

export const ASCRELW = 14532

export const ASCRELV = 14533

// 2.2.3.1
export const AEXTWB = 14534

export const AEXTWH = 14535

// 2.2.3.2
export const ACLOW = 14536

export const ACLOV = 14537

export const ACLZW = 14538

export const ACLZV = 14539

export const ACTOW = 14540

export const ACTOV = 14541

export const ACTZW = 14542

export const ACTZV = 14543

// 2.2.3.4
export const AREVBV = 14544

export const AREVB2_W = 14545

export const AREVB4_H = 14546

export const AREVB2_H = 14547

// 2.2.3.5
export const AREVH2_W = 14548

export const AREVHV = 14549

// 2.2.3.6
export const ABITREV4_B = 14550

export const ABITREV8_B = 14551

// 2.2.3.7
export const ABITREVW = 14552

export const ABITREVV = 14553

// 2.2.3.8
export const ABSTRINSW = 14554

export const ABSTRINSV = 14555

// 2.2.3.9
export const ABSTRPICKW = 14556

export const ABSTRPICKV = 14557

// 2.2.5.3
export const AMOVWP = 14558

export const AMOVVP = 14559

// 2.2.5.4. Prefetch Instructions
export const APRELD = 14560

export const APRELDX = 14561

// 2.2.9. CRC Check Instructions
export const ACRCWBW = 14562

export const ACRCWHW = 14563

export const ACRCWWW = 14564

export const ACRCWVW = 14565

export const ACRCCWBW = 14566

export const ACRCCWHW = 14567

export const ACRCCWWW = 14568

export const ACRCCWVW = 14569

// 2.2.10. Other Miscellaneous Instructions
export const ARDTIMELW = 14570

export const ARDTIMEHW = 14571

export const ARDTIMED = 14572

export const ACPUCFG = 14573

// 3.2.1.2
export const AFMADDF = 14574

export const AFMADDD = 14575

export const AFMSUBF = 14576

export const AFMSUBD = 14577

export const AFNMADDF = 14578

export const AFNMADDD = 14579

export const AFNMSUBF = 14580

export const AFNMSUBD = 14581

// 3.2.1.3
export const AFMINF = 14582

export const AFMIND = 14583

export const AFMAXF = 14584

export const AFMAXD = 14585

// 3.2.1.4
export const AFMAXAF = 14586

export const AFMAXAD = 14587

export const AFMINAF = 14588

export const AFMINAD = 14589

// 3.2.1.7
export const AFCOPYSGF = 14590

export const AFCOPYSGD = 14591

export const AFSCALEBF = 14592

export const AFSCALEBD = 14593

export const AFLOGBF = 14594

export const AFLOGBD = 14595

// 3.2.1.8
export const AFCLASSF = 14596

export const AFCLASSD = 14597

// 3.2.3.2
export const AFFINTFW = 14598

export const AFFINTFV = 14599

export const AFFINTDW = 14600

export const AFFINTDV = 14601

export const AFTINTWF = 14602

export const AFTINTWD = 14603

export const AFTINTVF = 14604

export const AFTINTVD = 14605

// 3.2.3.3
export const AFTINTRPWF = 14606

export const AFTINTRPWD = 14607

export const AFTINTRPVF = 14608

export const AFTINTRPVD = 14609

export const AFTINTRMWF = 14610

export const AFTINTRMWD = 14611

export const AFTINTRMVF = 14612

export const AFTINTRMVD = 14613

export const AFTINTRZWF = 14614

export const AFTINTRZWD = 14615

export const AFTINTRZVF = 14616

export const AFTINTRZVD = 14617

export const AFTINTRNEWF = 14618

export const AFTINTRNEWD = 14619

export const AFTINTRNEVF = 14620

export const AFTINTRNEVD = 14621

// 3.2.3.4
export const AFRINTF = 14622

export const AFRINTD = 14623

// 3.2.4.2
export const AFSEL = 14624

// LSX and LASX memory access instructions
export const AVMOVQ = 14625

export const AXVMOVQ = 14626

// LSX and LASX arithmetic instructions
export const AVADDB = 14627

export const AVADDH = 14628

export const AVADDW = 14629

export const AVADDV = 14630

export const AVADDQ = 14631

export const AXVADDB = 14632

export const AXVADDH = 14633

export const AXVADDW = 14634

export const AXVADDV = 14635

export const AXVADDQ = 14636

export const AVSUBB = 14637

export const AVSUBH = 14638

export const AVSUBW = 14639

export const AVSUBV = 14640

export const AVSUBQ = 14641

export const AXVSUBB = 14642

export const AXVSUBH = 14643

export const AXVSUBW = 14644

export const AXVSUBV = 14645

export const AXVSUBQ = 14646

export const AVADDBU = 14647

export const AVADDHU = 14648

export const AVADDWU = 14649

export const AVADDVU = 14650

export const AVSUBBU = 14651

export const AVSUBHU = 14652

export const AVSUBWU = 14653

export const AVSUBVU = 14654

export const AXVADDBU = 14655

export const AXVADDHU = 14656

export const AXVADDWU = 14657

export const AXVADDVU = 14658

export const AXVSUBBU = 14659

export const AXVSUBHU = 14660

export const AXVSUBWU = 14661

export const AXVSUBVU = 14662

export const AVSADDB = 14663

export const AVSADDH = 14664

export const AVSADDW = 14665

export const AVSADDV = 14666

export const AVSSUBB = 14667

export const AVSSUBH = 14668

export const AVSSUBW = 14669

export const AVSSUBV = 14670

export const AVSADDBU = 14671

export const AVSADDHU = 14672

export const AVSADDWU = 14673

export const AVSADDVU = 14674

export const AVSSUBBU = 14675

export const AVSSUBHU = 14676

export const AVSSUBWU = 14677

export const AVSSUBVU = 14678

export const AXVSADDB = 14679

export const AXVSADDH = 14680

export const AXVSADDW = 14681

export const AXVSADDV = 14682

export const AXVSSUBB = 14683

export const AXVSSUBH = 14684

export const AXVSSUBW = 14685

export const AXVSSUBV = 14686

export const AXVSADDBU = 14687

export const AXVSADDHU = 14688

export const AXVSADDWU = 14689

export const AXVSADDVU = 14690

export const AXVSSUBBU = 14691

export const AXVSSUBHU = 14692

export const AXVSSUBWU = 14693

export const AXVSSUBVU = 14694

// LSX and LASX Bit-manipulation Instructions
export const AVANDB = 14695

export const AVORB = 14696

export const AVXORB = 14697

export const AVNORB = 14698

export const AXVANDB = 14699

export const AXVORB = 14700

export const AXVXORB = 14701

export const AXVNORB = 14702

export const AVANDV = 14703

export const AVORV = 14704

export const AVXORV = 14705

export const AVNORV = 14706

export const AVANDNV = 14707

export const AVORNV = 14708

export const AXVANDV = 14709

export const AXVORV = 14710

export const AXVXORV = 14711

export const AXVNORV = 14712

export const AXVANDNV = 14713

export const AXVORNV = 14714

export const AVPCNTB = 14715

export const AVPCNTH = 14716

export const AVPCNTW = 14717

export const AVPCNTV = 14718

export const AXVPCNTB = 14719

export const AXVPCNTH = 14720

export const AXVPCNTW = 14721

export const AXVPCNTV = 14722

export const AVBITCLRB = 14723

export const AVBITCLRH = 14724

export const AVBITCLRW = 14725

export const AVBITCLRV = 14726

export const AVBITSETB = 14727

export const AVBITSETH = 14728

export const AVBITSETW = 14729

export const AVBITSETV = 14730

export const AVBITREVB = 14731

export const AVBITREVH = 14732

export const AVBITREVW = 14733

export const AVBITREVV = 14734

export const AXVBITCLRB = 14735

export const AXVBITCLRH = 14736

export const AXVBITCLRW = 14737

export const AXVBITCLRV = 14738

export const AXVBITSETB = 14739

export const AXVBITSETH = 14740

export const AXVBITSETW = 14741

export const AXVBITSETV = 14742

export const AXVBITREVB = 14743

export const AXVBITREVH = 14744

export const AXVBITREVW = 14745

export const AXVBITREVV = 14746

// LSX and LASX integer comparison instruction
export const AVSEQB = 14747

export const AXVSEQB = 14748

export const AVSEQH = 14749

export const AXVSEQH = 14750

export const AVSEQW = 14751

export const AXVSEQW = 14752

export const AVSEQV = 14753

export const AXVSEQV = 14754

export const AVSLTB = 14755

export const AVSLTH = 14756

export const AVSLTW = 14757

export const AVSLTV = 14758

export const AVSLTBU = 14759

export const AVSLTHU = 14760

export const AVSLTWU = 14761

export const AVSLTVU = 14762

export const AXVSLTB = 14763

export const AXVSLTH = 14764

export const AXVSLTW = 14765

export const AXVSLTV = 14766

export const AXVSLTBU = 14767

export const AXVSLTHU = 14768

export const AXVSLTWU = 14769

export const AXVSLTVU = 14770

// LSX and LASX integer div and mod instructions
export const AVDIVB = 14771

export const AVDIVH = 14772

export const AVDIVW = 14773

export const AVDIVV = 14774

export const AVDIVBU = 14775

export const AVDIVHU = 14776

export const AVDIVWU = 14777

export const AVDIVVU = 14778

export const AVMODB = 14779

export const AVMODH = 14780

export const AVMODW = 14781

export const AVMODV = 14782

export const AVMODBU = 14783

export const AVMODHU = 14784

export const AVMODWU = 14785

export const AVMODVU = 14786

export const AXVDIVB = 14787

export const AXVDIVH = 14788

export const AXVDIVW = 14789

export const AXVDIVV = 14790

export const AXVDIVBU = 14791

export const AXVDIVHU = 14792

export const AXVDIVWU = 14793

export const AXVDIVVU = 14794

export const AXVMODB = 14795

export const AXVMODH = 14796

export const AXVMODW = 14797

export const AXVMODV = 14798

export const AXVMODBU = 14799

export const AXVMODHU = 14800

export const AXVMODWU = 14801

export const AXVMODVU = 14802

// LSX and LASX shift operation instructions
export const AVSLLB = 14803

export const AVSLLH = 14804

export const AVSLLW = 14805

export const AVSLLV = 14806

export const AVSRLB = 14807

export const AVSRLH = 14808

export const AVSRLW = 14809

export const AVSRLV = 14810

export const AVSRAB = 14811

export const AVSRAH = 14812

export const AVSRAW = 14813

export const AVSRAV = 14814

export const AVROTRB = 14815

export const AVROTRH = 14816

export const AVROTRW = 14817

export const AVROTRV = 14818

export const AXVSLLB = 14819

export const AXVSLLH = 14820

export const AXVSLLW = 14821

export const AXVSLLV = 14822

export const AXVSRLB = 14823

export const AXVSRLH = 14824

export const AXVSRLW = 14825

export const AXVSRLV = 14826

export const AXVSRAB = 14827

export const AXVSRAH = 14828

export const AXVSRAW = 14829

export const AXVSRAV = 14830

export const AXVROTRB = 14831

export const AXVROTRH = 14832

export const AXVROTRW = 14833

export const AXVROTRV = 14834

// LSX and LASX move and shuffle instructions
export const AVILVLB = 14835

export const AVILVLH = 14836

export const AVILVLW = 14837

export const AVILVLV = 14838

export const AVILVHB = 14839

export const AVILVHH = 14840

export const AVILVHW = 14841

export const AVILVHV = 14842

export const AXVILVLB = 14843

export const AXVILVLH = 14844

export const AXVILVLW = 14845

export const AXVILVLV = 14846

export const AXVILVHB = 14847

export const AXVILVHH = 14848

export const AXVILVHW = 14849

export const AXVILVHV = 14850

// LSX and LASX integer mul instructions
export const AVMULB = 14851

export const AVMULH = 14852

export const AVMULW = 14853

export const AVMULV = 14854

export const AVMUHB = 14855

export const AVMUHH = 14856

export const AVMUHW = 14857

export const AVMUHV = 14858

export const AVMUHBU = 14859

export const AVMUHHU = 14860

export const AVMUHWU = 14861

export const AVMUHVU = 14862

export const AXVMULB = 14863

export const AXVMULH = 14864

export const AXVMULW = 14865

export const AXVMULV = 14866

export const AXVMUHB = 14867

export const AXVMUHH = 14868

export const AXVMUHW = 14869

export const AXVMUHV = 14870

export const AXVMUHBU = 14871

export const AXVMUHHU = 14872

export const AXVMUHWU = 14873

export const AXVMUHVU = 14874

// LSX and LASX floating point instructions
export const AVFSQRTF = 14875

export const AVFSQRTD = 14876

export const AVFRECIPF = 14877

export const AVFRECIPD = 14878

export const AVFRSQRTF = 14879

export const AVFRSQRTD = 14880

export const AXVFSQRTF = 14881

export const AXVFSQRTD = 14882

export const AXVFRECIPF = 14883

export const AXVFRECIPD = 14884

export const AXVFRSQRTF = 14885

export const AXVFRSQRTD = 14886

export const AVADDF = 14887

export const AVADDD = 14888

export const AVSUBF = 14889

export const AVSUBD = 14890

export const AVMULF = 14891

export const AVMULD = 14892

export const AVDIVF = 14893

export const AVDIVD = 14894

export const AXVADDF = 14895

export const AXVADDD = 14896

export const AXVSUBF = 14897

export const AXVSUBD = 14898

export const AXVMULF = 14899

export const AXVMULD = 14900

export const AXVDIVF = 14901

export const AXVDIVD = 14902

export const AVFCLASSF = 14903

export const AVFCLASSD = 14904

export const AXVFCLASSF = 14905

export const AXVFCLASSD = 14906

// LSX and LASX floating point conversion instructions
export const AVFRINTRNEF = 14907

export const AVFRINTRNED = 14908

export const AVFRINTRZF = 14909

export const AVFRINTRZD = 14910

export const AVFRINTRPF = 14911

export const AVFRINTRPD = 14912

export const AVFRINTRMF = 14913

export const AVFRINTRMD = 14914

export const AVFRINTF = 14915

export const AVFRINTD = 14916

export const AXVFRINTRNEF = 14917

export const AXVFRINTRNED = 14918

export const AXVFRINTRZF = 14919

export const AXVFRINTRZD = 14920

export const AXVFRINTRPF = 14921

export const AXVFRINTRPD = 14922

export const AXVFRINTRMF = 14923

export const AXVFRINTRMD = 14924

export const AXVFRINTF = 14925

export const AXVFRINTD = 14926

// LSX and LASX integer neg instructions
export const AVNEGB = 14927

export const AVNEGH = 14928

export const AVNEGW = 14929

export const AVNEGV = 14930

export const AXVNEGB = 14931

export const AXVNEGH = 14932

export const AXVNEGW = 14933

export const AXVNEGV = 14934

// LSX and LASX mul instructions that operate on even or odd positions
export const AVMULWEVHB = 14935

export const AVMULWEVWH = 14936

export const AVMULWEVVW = 14937

export const AVMULWEVQV = 14938

export const AVMULWODHB = 14939

export const AVMULWODWH = 14940

export const AVMULWODVW = 14941

export const AVMULWODQV = 14942

export const AVMULWEVHBU = 14943

export const AVMULWEVWHU = 14944

export const AVMULWEVVWU = 14945

export const AVMULWEVQVU = 14946

export const AVMULWODHBU = 14947

export const AVMULWODWHU = 14948

export const AVMULWODVWU = 14949

export const AVMULWODQVU = 14950

export const AXVMULWEVHB = 14951

export const AXVMULWEVWH = 14952

export const AXVMULWEVVW = 14953

export const AXVMULWEVQV = 14954

export const AXVMULWODHB = 14955

export const AXVMULWODWH = 14956

export const AXVMULWODVW = 14957

export const AXVMULWODQV = 14958

export const AXVMULWEVHBU = 14959

export const AXVMULWEVWHU = 14960

export const AXVMULWEVVWU = 14961

export const AXVMULWEVQVU = 14962

export const AXVMULWODHBU = 14963

export const AXVMULWODWHU = 14964

export const AXVMULWODVWU = 14965

export const AXVMULWODQVU = 14966

export const AVMULWEVHBUB = 14967

export const AVMULWEVWHUH = 14968

export const AVMULWEVVWUW = 14969

export const AVMULWEVQVUV = 14970

export const AVMULWODHBUB = 14971

export const AVMULWODWHUH = 14972

export const AVMULWODVWUW = 14973

export const AVMULWODQVUV = 14974

export const AXVMULWEVHBUB = 14975

export const AXVMULWEVWHUH = 14976

export const AXVMULWEVVWUW = 14977

export const AXVMULWEVQVUV = 14978

export const AXVMULWODHBUB = 14979

export const AXVMULWODWHUH = 14980

export const AXVMULWODVWUW = 14981

export const AXVMULWODQVUV = 14982

export const AVADDWEVHB = 14983

export const AVADDWEVWH = 14984

export const AVADDWEVVW = 14985

export const AVADDWEVQV = 14986

export const AVSUBWEVHB = 14987

export const AVSUBWEVWH = 14988

export const AVSUBWEVVW = 14989

export const AVSUBWEVQV = 14990

export const AVADDWODHB = 14991

export const AVADDWODWH = 14992

export const AVADDWODVW = 14993

export const AVADDWODQV = 14994

export const AVSUBWODHB = 14995

export const AVSUBWODWH = 14996

export const AVSUBWODVW = 14997

export const AVSUBWODQV = 14998

export const AXVADDWEVHB = 14999

export const AXVADDWEVWH = 15000

export const AXVADDWEVVW = 15001

export const AXVADDWEVQV = 15002

export const AXVSUBWEVHB = 15003

export const AXVSUBWEVWH = 15004

export const AXVSUBWEVVW = 15005

export const AXVSUBWEVQV = 15006

export const AXVADDWODHB = 15007

export const AXVADDWODWH = 15008

export const AXVADDWODVW = 15009

export const AXVADDWODQV = 15010

export const AXVSUBWODHB = 15011

export const AXVSUBWODWH = 15012

export const AXVSUBWODVW = 15013

export const AXVSUBWODQV = 15014

export const AVADDWEVHBU = 15015

export const AVADDWEVWHU = 15016

export const AVADDWEVVWU = 15017

export const AVADDWEVQVU = 15018

export const AVSUBWEVHBU = 15019

export const AVSUBWEVWHU = 15020

export const AVSUBWEVVWU = 15021

export const AVSUBWEVQVU = 15022

export const AVADDWODHBU = 15023

export const AVADDWODWHU = 15024

export const AVADDWODVWU = 15025

export const AVADDWODQVU = 15026

export const AVSUBWODHBU = 15027

export const AVSUBWODWHU = 15028

export const AVSUBWODVWU = 15029

export const AVSUBWODQVU = 15030

export const AXVADDWEVHBU = 15031

export const AXVADDWEVWHU = 15032

export const AXVADDWEVVWU = 15033

export const AXVADDWEVQVU = 15034

export const AXVSUBWEVHBU = 15035

export const AXVSUBWEVWHU = 15036

export const AXVSUBWEVVWU = 15037

export const AXVSUBWEVQVU = 15038

export const AXVADDWODHBU = 15039

export const AXVADDWODWHU = 15040

export const AXVADDWODVWU = 15041

export const AXVADDWODQVU = 15042

export const AXVSUBWODHBU = 15043

export const AXVSUBWODWHU = 15044

export const AXVSUBWODVWU = 15045

export const AXVSUBWODQVU = 15046

export const AVMADDB = 15047

export const AVMADDH = 15048

export const AVMADDW = 15049

export const AVMADDV = 15050

export const AVMSUBB = 15051

export const AVMSUBH = 15052

export const AVMSUBW = 15053

export const AVMSUBV = 15054

export const AXVMADDB = 15055

export const AXVMADDH = 15056

export const AXVMADDW = 15057

export const AXVMADDV = 15058

export const AXVMSUBB = 15059

export const AXVMSUBH = 15060

export const AXVMSUBW = 15061

export const AXVMSUBV = 15062

export const AVMADDWEVHB = 15063

export const AVMADDWEVWH = 15064

export const AVMADDWEVVW = 15065

export const AVMADDWEVQV = 15066

export const AVMADDWODHB = 15067

export const AVMADDWODWH = 15068

export const AVMADDWODVW = 15069

export const AVMADDWODQV = 15070

export const AVMADDWEVHBU = 15071

export const AVMADDWEVWHU = 15072

export const AVMADDWEVVWU = 15073

export const AVMADDWEVQVU = 15074

export const AVMADDWODHBU = 15075

export const AVMADDWODWHU = 15076

export const AVMADDWODVWU = 15077

export const AVMADDWODQVU = 15078

export const AVMADDWEVHBUB = 15079

export const AVMADDWEVWHUH = 15080

export const AVMADDWEVVWUW = 15081

export const AVMADDWEVQVUV = 15082

export const AVMADDWODHBUB = 15083

export const AVMADDWODWHUH = 15084

export const AVMADDWODVWUW = 15085

export const AVMADDWODQVUV = 15086

export const AXVMADDWEVHB = 15087

export const AXVMADDWEVWH = 15088

export const AXVMADDWEVVW = 15089

export const AXVMADDWEVQV = 15090

export const AXVMADDWODHB = 15091

export const AXVMADDWODWH = 15092

export const AXVMADDWODVW = 15093

export const AXVMADDWODQV = 15094

export const AXVMADDWEVHBU = 15095

export const AXVMADDWEVWHU = 15096

export const AXVMADDWEVVWU = 15097

export const AXVMADDWEVQVU = 15098

export const AXVMADDWODHBU = 15099

export const AXVMADDWODWHU = 15100

export const AXVMADDWODVWU = 15101

export const AXVMADDWODQVU = 15102

export const AXVMADDWEVHBUB = 15103

export const AXVMADDWEVWHUH = 15104

export const AXVMADDWEVVWUW = 15105

export const AXVMADDWEVQVUV = 15106

export const AXVMADDWODHBUB = 15107

export const AXVMADDWODWHUH = 15108

export const AXVMADDWODVWUW = 15109

export const AXVMADDWODQVUV = 15110

export const AVSHUF4_IB = 15111

export const AVSHUF4_IH = 15112

export const AVSHUF4_IW = 15113

export const AVSHUF4_IV = 15114

export const AXVSHUF4_IB = 15115

export const AXVSHUF4_IH = 15116

export const AXVSHUF4_IW = 15117

export const AXVSHUF4_IV = 15118

export const AVSHUFB = 15119

export const AVSHUFH = 15120

export const AVSHUFW = 15121

export const AVSHUFV = 15122

export const AXVSHUFB = 15123

export const AXVSHUFH = 15124

export const AXVSHUFW = 15125

export const AXVSHUFV = 15126

export const AVPERMIW = 15127

export const AXVPERMIW = 15128

export const AXVPERMIV = 15129

export const AXVPERMIQ = 15130

export const AVEXTRINSB = 15131

export const AVEXTRINSH = 15132

export const AVEXTRINSW = 15133

export const AVEXTRINSV = 15134

export const AXVEXTRINSB = 15135

export const AXVEXTRINSH = 15136

export const AXVEXTRINSW = 15137

export const AXVEXTRINSV = 15138

export const AVSETEQV = 15139

export const AVSETNEV = 15140

export const AVSETANYEQB = 15141

export const AVSETANYEQH = 15142

export const AVSETANYEQW = 15143

export const AVSETANYEQV = 15144

export const AVSETALLNEB = 15145

export const AVSETALLNEH = 15146

export const AVSETALLNEW = 15147

export const AVSETALLNEV = 15148

export const AXVSETEQV = 15149

export const AXVSETNEV = 15150

export const AXVSETANYEQB = 15151

export const AXVSETANYEQH = 15152

export const AXVSETANYEQW = 15153

export const AXVSETANYEQV = 15154

export const AXVSETALLNEB = 15155

export const AXVSETALLNEH = 15156

export const AXVSETALLNEW = 15157

export const AXVSETALLNEV = 15158

export const ALAST = 15159

// aliases
export const AJMP = obj::AJMP

export const AJAL = obj::ACALL

export const ARET = obj::ARET
