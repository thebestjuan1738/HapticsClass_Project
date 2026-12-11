function cls = lt_classify(rr, alpha, c1, c2)
% Artefact classification of an RR (here: pulse-to-pulse) interval series,
% as in Lipponen & Tarvainen (2019), Section 2 and Figure 1. Equation
% numbers refer to the paper. rr is a column vector in seconds.
% Returns logical vectors (one per interval): ectopic, longshort, missed,
% extra, any; and the thresholds th1, th2 for plotting/checking.
    rr = rr(:);
    N  = numel(rr);

    % Eq. 1: successive differences, dRRs(1) = 0
    dRRs = [0; diff(rr)];
    % Eq. 2: Th1 = alpha * quartile deviation of |dRRs| over 91 beats
    th1 = alpha * moving_qd(abs(dRRs), 45);
    % Eq. 3
    dRR = dRRs ./ th1;

    % Eq. 4: difference from the 11-beat median RR (medRR)
    medRR = movmedian(rr, 11);              % window j-5 ... j+5
    mRRs  = rr - medRR;
    % Eq. 5: negative values doubled, so extra and missed beats scale alike
    mRRs(mRRs < 0) = 2 * mRRs(mRRs < 0);
    % Eq. 6: Th2 = alpha * quartile deviation of |mRRs| over 91 beats
    th2 = alpha * moving_qd(abs(mRRs), 45);
    % Eq. 7
    mRR = mRRs ./ th2;

    % Neighbours of dRR; beyond either end of the series counts as 0
    d_prev  = [0; dRR(1:end-1)];
    d_next  = [dRR(2:end); 0];
    d_next2 = [dRR(3:end); 0; 0];

    % Eq. 8-9: subspace S1
    S11 = dRR;
    S12 = zeros(N, 1);
    pos = dRR > 0;
    S12(pos)  = max(d_prev(pos),  d_next(pos));
    S12(~pos) = min(d_prev(~pos), d_next(~pos));

    % Eq. 10: ectopic beat. The paper's Figure 1 gives the sign of c2 the
    % other way round; Eq. 10 (text) is followed here.
    ectopic = (S11 > 1 & S12 < -c1 * S11 - c2) | ...
              (S11 < -1 & S12 > -c1 * S11 + c2);

    % Eq. 11-12: subspace S2
    S21 = dRR;
    S22 = zeros(N, 1);
    nonneg = dRR >= 0;
    S22(nonneg)  = min(d_next(nonneg),  d_next2(nonneg));
    S22(~nonneg) = max(d_next(~nonneg), d_next2(~nonneg));

    % Eq. 13: long or short beat. The printed equation repeats its first
    % line; the second line is the mirror case (S21 < -1 AND S22 > 1), as
    % in Figure 1.
    longshort = (S21 > 1 & S22 < -1) | (S21 < -1 & S22 > 1) | abs(mRR) > 3;
    % "...as well as the following beat j+1 if |dRR(j+1)| < |dRR(j+2)|"
    also_next = longshort & abs(d_next) < abs(d_next2);
    longshort([false; also_next(1:end-1)]) = true;
    longshort = longshort & ~ectopic;       % Figure 1: ectopic test comes first

    % Eq. 14-15: a long beat that is really a missed beat, or a short beat
    % that is really an extra detection. Long/short is taken from the sign
    % of RR(j) - medRR(j) (the paper does not define it separately).
    rr_next = [rr(2:end); NaN];
    missed = longshort & rr > medRR & abs(rr / 2 - medRR) < th2;
    extra  = longshort & rr < medRR & abs(rr + rr_next - medRR) < th2;

    % Figure 1: an extra beat is corrected as RR(j)+RR(j+1), so interval
    % j+1 is part of that correction and gets no correction of its own.
    part_of_extra = [false; extra(1:end-1)];
    any_artefact  = ectopic | longshort | part_of_extra;
    ectopic(part_of_extra)   = false;
    longshort(part_of_extra) = false;
    missed(part_of_extra)    = false;

    cls = struct('ectopic', ectopic, 'longshort', longshort, 'missed', missed, ...
        'extra', extra, 'any', any_artefact, 'th1', th1, 'th2', th2);
end

function qd = moving_qd(x, half_width)
% Quartile deviation, (Q3 - Q1) / 2, over x(j-half_width ... j+half_width),
% truncated at the ends of the series.
    n  = numel(x);
    qd = zeros(n, 1);
    for j = 1:n
        w = x(max(1, j - half_width) : min(n, j + half_width));
        q = prctile(w, [25 75]);
        qd(j) = (q(2) - q(1)) / 2;
    end
    qd(qd == 0) = eps;                      % guard against dividing by zero
end
