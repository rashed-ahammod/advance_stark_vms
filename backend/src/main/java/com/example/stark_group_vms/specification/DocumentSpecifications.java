package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.DocumentFilter;
import com.example.stark_group_vms.entity.VehicleDocument;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.jpa.domain.Specification;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/**
 * Fleet-wide document filtering. Expiry status is not a column - it is derived
 * from the expiry date - so it is translated here into the date comparison that
 * produces it, which keeps the filtering in the database instead of loading every
 * document and sieving it in memory.
 */
public final class DocumentSpecifications {

    private DocumentSpecifications() {
    }

    public static Specification<VehicleDocument> matching(DocumentFilter filter, LocalDate today,
                                                          int warningDays) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                Expression<String> vehicleNumber = root.get("vehicle").get("vehicleNumber");
                predicates.add(builder.or(
                        builder.like(builder.lower(vehicleNumber), pattern),
                        builder.like(builder.lower(root.get("documentNumber")), pattern),
                        builder.like(builder.lower(root.get("fileName")), pattern),
                        builder.like(builder.lower(root.get("notes")), pattern)));
            }

            if (filter.documentType() != null) {
                predicates.add(builder.equal(root.get("documentType"), filter.documentType()));
            }
            if (filter.vehicleId() != null) {
                predicates.add(builder.equal(root.get("vehicle").get("id"), filter.vehicleId()));
            }
            if (filter.expiryStatus() != null) {
                predicates.add(expiryPredicate(root, builder, filter, today, warningDays));
            }

            return builder.and(predicates.toArray(new Predicate[0]));
        };
    }

    private static Predicate expiryPredicate(jakarta.persistence.criteria.Root<VehicleDocument> root,
                                             jakarta.persistence.criteria.CriteriaBuilder builder,
                                             DocumentFilter filter, LocalDate today,
                                             int warningDays) {
        Expression<LocalDate> expiryDate = root.get("expiryDate");
        LocalDate warnUntil = today.plusDays(warningDays);

        return switch (filter.expiryStatus()) {
            case NO_EXPIRY -> builder.isNull(expiryDate);
            case EXPIRED -> builder.lessThan(expiryDate, today);
            case EXPIRING_SOON -> builder.and(
                    builder.greaterThanOrEqualTo(expiryDate, today),
                    builder.lessThanOrEqualTo(expiryDate, warnUntil));
            case VALID -> builder.greaterThan(expiryDate, warnUntil);
        };
    }

    private static String normalize(String search) {
        if (search == null || search.isBlank()) {
            return null;
        }
        return search.trim().toLowerCase();
    }
}
