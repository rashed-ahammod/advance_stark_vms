package com.example.stark_group_vms.specification;

import com.example.stark_group_vms.dto.DriverFilter;
import com.example.stark_group_vms.entity.Driver;
import com.example.stark_group_vms.entity.Vehicle;
import jakarta.persistence.criteria.CriteriaBuilder;
import jakarta.persistence.criteria.CriteriaQuery;
import jakarta.persistence.criteria.Expression;
import jakarta.persistence.criteria.Predicate;
import jakarta.persistence.criteria.Root;
import jakarta.persistence.criteria.Subquery;
import org.springframework.data.jpa.domain.Specification;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;

/** The driver counterpart of {@link VehicleSpecifications}. */
public final class DriverSpecifications {

    private static final List<String> SEARCHABLE_FIELDS =
            List.of("fullName", "phone", "licenceNumber", "nationalId", "email");

    private DriverSpecifications() {
    }

    public static Specification<Driver> matching(DriverFilter filter, LocalDate today,
                                                 int warningDays) {
        return (root, query, builder) -> {
            List<Predicate> predicates = new ArrayList<>();

            String search = normalize(filter.search());
            if (search != null) {
                String pattern = "%" + search + "%";
                List<Predicate> anyField = new ArrayList<>();
                for (String field : SEARCHABLE_FIELDS) {
                    Expression<String> column = root.get(field);
                    anyField.add(builder.like(builder.lower(column), pattern));
                }
                predicates.add(builder.or(anyField.toArray(new Predicate[0])));
            }

            if (filter.status() != null) {
                predicates.add(builder.equal(root.get("status"), filter.status()));
            }
            if (filter.licenceExpiryStatus() != null) {
                predicates.add(licencePredicate(root, builder, filter, today, warningDays));
            }
            if (filter.assigned() != null) {
                predicates.add(assignedPredicate(root, query, builder, filter.assigned()));
            }

            return builder.and(predicates.toArray(new Predicate[0]));
        };
    }

    /**
     * The licence's expiry status is not a column, so it becomes the date
     * comparison that produces it. The boundaries match
     * {@code DocumentExpiryStatus} exactly, so a filtered list cannot disagree with
     * the status each driver in it reports.
     */
    private static Predicate licencePredicate(Root<Driver> root, CriteriaBuilder builder,
                                              DriverFilter filter, LocalDate today,
                                              int warningDays) {
        Expression<LocalDate> expiryDate = root.get("licenceExpiryDate");
        LocalDate warnUntil = today.plusDays(warningDays);

        return switch (filter.licenceExpiryStatus()) {
            case NO_EXPIRY -> builder.isNull(expiryDate);
            case EXPIRED -> builder.lessThan(expiryDate, today);
            case EXPIRING_SOON -> builder.and(
                    builder.greaterThanOrEqualTo(expiryDate, today),
                    builder.lessThanOrEqualTo(expiryDate, warnUntil));
            case VALID -> builder.greaterThan(expiryDate, warnUntil);
        };
    }

    /**
     * A driver holds no reference to a vehicle - the vehicle points at the driver -
     * so being assigned is asked of the vehicles, as an EXISTS subquery. Doing it
     * this way keeps the narrowing in the database, so paging still counts only the
     * drivers that match.
     */
    private static Predicate assignedPredicate(Root<Driver> root, CriteriaQuery<?> query,
                                               CriteriaBuilder builder, boolean assigned) {
        Subquery<Integer> holder = query.subquery(Integer.class);
        Root<Vehicle> vehicle = holder.from(Vehicle.class);
        holder.select(builder.literal(1))
                .where(builder.equal(vehicle.get("driver"), root));
        Predicate exists = builder.exists(holder);
        return assigned ? exists : builder.not(exists);
    }

    private static String normalize(String search) {
        if (search == null || search.isBlank()) {
            return null;
        }
        return search.trim().toLowerCase();
    }
}
